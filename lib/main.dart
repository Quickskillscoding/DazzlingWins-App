import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'core/api.dart';
import 'core/access_gate.dart';
import 'core/app_state.dart';
import 'core/notification_inbox.dart';
import 'core/push.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/google_auth.dart';
import 'features/games/games_repo.dart';
import 'features/shell/home_shell.dart';
import 'features/splash/splash_screen.dart';
import 'widgets/access_gate_ui.dart';

final navigatorKey = GlobalKey<NavigatorState>();

/// True once the splash screen has handed over (until then the splash decides the first screen).
final appStarted = ValueNotifier<bool>(false);

/// Google sign-in problems for the sign-in screen to show.
final googleAuthError = ValueNotifier<String?>(null);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts load from Google once, then come from the device cache (fallback: system font).
  GoogleFonts.config.allowRuntimeFetching = true;
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: AppColors.bg,
    systemNavigationBarIconBrightness: Brightness.light,
  ));

  // Session expired for good (refresh refused / banned): back to sign-in from anywhere.
  ApiClient.instance.onSignedOut = () {
    AppState.instance.reset();
    NotificationInbox.instance.reset();
    // The session is already gone: drop this phone's push token so no more pushes arrive.
    unawaited(AppPush.signOut());
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthScreen()),
      (_) => false,
    );
    AppAccess.instance.reset();
    final forVpn = ApiClient.instance.signOutForVpn;
    ApiClient.instance.signOutForVpn = false;
    final reason = ApiClient.instance.takeSignOutReason();
    if (forVpn) {
      // "Your IP is not supported – You are blocked", over the sign-in screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = navigatorKey.currentContext;
        if (context != null) showVpnBlockedPopup(context, message: reason);
      });
    } else if (reason != null) {
      // A ban explains itself on the sign-in screen.
      googleAuthError.value = reason;
    }
  };

  // Google sign-in returns to the app as a deep link (dazzlingwins://auth?code=…).
  GoogleAuth.onResult = (error) async {
    if (error != null) {
      // A VPN refusal gets the "IP not supported" window; other errors show on the sign-in screen.
      final context = navigatorKey.currentContext;
      if (error.toLowerCase().startsWith('your ip is not supported') && context != null) {
        googleAuthError.value = '';
        await showVpnBlockedPopup(context);
        return;
      }
      googleAuthError.value = error;
      return;
    }
    googleAuthError.value = null;
    if (!appStarted.value) return; // the splash sees the new session and opens the app itself
    await AppState.instance.refreshAll().timeout(const Duration(seconds: 6), onTimeout: () {});
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeShell()),
      (_) => false,
    );
  };
  GoogleAuth.listen();

  runApp(const DazzlingWinsApp());
}

class DazzlingWinsApp extends StatelessWidget {
  const DazzlingWinsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DazzlingWins',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: AppTheme.build(),
      // Keep text readable but never let a huge system font size break layouts.
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final scale = media.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.2);
        return MediaQuery(data: media.copyWith(textScaler: scale), child: child!);
      },
      home: SplashScreen(
        onReady: (context) async {
          await Session.instance.load();
          final next = Session.instance.isSignedIn ? const HomeShell() : const AuthScreen();
          // Game list and pictures start loading now, so the cards are ready on the home screen.
          unawaited(GamesRepo.instance.load().then(warmGameCards).catchError((Object _) {}));
          if (Session.instance.isSignedIn) {
            // With last session's data on the phone the app opens at once and refreshes in the
            // background; only a first run waits (briefly) for the network.
            final refresh = AppState.instance.refreshAll();
            if (!await AppState.instance.loadFromDisk()) {
              await refresh.timeout(const Duration(seconds: 6), onTimeout: () {});
            }
          }
          return next;
        },
      ),
    );
  }
}

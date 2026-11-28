import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api.dart';
import '../../core/app_state.dart';
import '../../core/live.dart';
import '../../core/session.dart';
import '../../core/theme.dart';
import '../../widgets/ui.dart';
import 'deals_models.dart';

/// Loads the offers and this player's status from the website.
Future<DealsData> fetchDeals() async => DealsData.fromJson(await ApiClient.instance.get('/api/dazzling-deals'));

/// Claims one deal (POST /api/dazzling-deals/{kind}/claim). Returns null on success, else the
/// server's own message.
Future<String?> claimDeal(String kind) async {
  try {
    final d = await ApiClient.instance.post('/api/dazzling-deals/$kind/claim', const <String, dynamic>{});
    if (d['rewardWallet'] is num) AppState.instance.applyWallet({'rewardWallet': d['rewardWallet']});
    unawaited(AppState.instance.refreshWallet().catchError((_) {}));
    return null;
  } on ApiException catch (e) {
    return e.message;
  } catch (_) {
    return 'This deal could not be claimed. Please try again.';
  }
}

const Map<String, IconData> _icons = {
  'weekly': Icons.event_available_rounded,
  'loyalty': Icons.workspace_premium_rounded,
  'daybreak': Icons.toll_rounded,
  'fullmoon': Icons.date_range_rounded,
};

/// Dazzling Deals: the same four cards as the website, built by buildDealCards. Texts, amounts and
/// on/off switches come from the desk and refresh every few seconds while this screen is open.
class DealsScreen extends StatefulWidget {
  const DealsScreen({super.key, this.onPlay});

  /// Kept for the Home tile's constructor.
  final VoidCallback? onPlay;

  @override
  State<DealsScreen> createState() => _DealsScreenState();
}

class _DealsScreenState extends State<DealsScreen> with WidgetsBindingObserver {
  static const _refreshEvery = Duration(seconds: 8);

  DealsData? _data;
  String? _loadError;
  final Map<String, String> _errors = {};
  final Set<String> _claimed = {};
  String? _busy;
  bool _loading = false;
  bool _foreground = true;
  Timer? _timer;
  StreamSubscription<String>? _live;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _live = LiveSignals.instance.events.listen((_) {
      if (_busy == null) _load(quiet: true);
    });
    _load();
    _timer = Timer.periodic(_refreshEvery, (_) {
      if (_foreground && _busy == null) _load(quiet: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _live?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _load(quiet: true);
  }

  Future<void> _load({bool quiet = false}) async {
    if (_loading) return;
    _loading = true;
    try {
      final data = await fetchDeals();
      if (!mounted || _busy != null) return;
      if (_data == null || _data!.signature != data.signature || _loadError != null) {
        setState(() {
          _data = data;
          _loadError = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted && !quiet && _data == null) setState(() => _loadError = e.message);
    } catch (_) {
      if (mounted && !quiet && _data == null) setState(() => _loadError = 'Could not load Dazzling Deals. Please try again.');
    } finally {
      _loading = false;
    }
  }

  Future<void> _claim(String kind) async {
    if (_busy != null) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _busy = kind;
      _errors.remove(kind);
    });
    final error = await claimDeal(kind);
    if (!mounted) return;
    setState(() {
      _busy = null;
      if (error == null) {
        _claimed.add(kind);
      } else {
        _errors[kind] = error;
      }
    });
    unawaited(_load(quiet: true));
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final cards = data == null ? const <DealCard>[] : buildDealCards(data.settings, data.signedIn ? data.status : null);
    final banner = data == null ? null : dealBanner(data.settings, cards);
    return Scaffold(
      appBar: AppBar(title: const Text('Dazzling Deals')),
      body: AppBackground(
        child: data == null && _loadError != null
            ? Center(child: ErrorRetry(message: _loadError!, onRetry: _load))
            : RefreshIndicator(
                onRefresh: () => _load(quiet: _data != null),
                color: AppColors.gold,
                backgroundColor: AppColors.surface2,
                child: ListView(
                  physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
                  children: [
                    Row(children: [
                      const Icon(Icons.redeem_rounded, size: 14, color: AppColors.gold),
                      const SizedBox(width: 6),
                      Text('REWARDS', style: AppTheme.body(11, weight: FontWeight.w800, color: AppColors.gold)),
                    ]),
                    const SizedBox(height: 6),
                    Text('Dazzling Deals', style: AppTheme.display(28, color: AppColors.goldLight)),
                    const SizedBox(height: 14),
                    if (data != null && !data.ready) ...[
                      const _Note(text: 'Dazzling Deals are being set up. Check back soon.', color: AppColors.muted),
                      const SizedBox(height: 12),
                    ],
                    if (data == null)
                      for (var i = 0; i < 4; i++) ...[
                        Container(height: 250, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.04), borderRadius: BorderRadius.circular(24))),
                        const SizedBox(height: 14),
                      ]
                    else if (cards.isEmpty)
                      const _Note(text: kDealEmptyText, color: AppColors.muted)
                    else
                      for (final card in cards) ...[
                        _CardView(
                          card: card,
                          busy: _busy == card.kind,
                          disabled: _busy != null,
                          error: _errors[card.kind],
                          justClaimed: _claimed.contains(card.kind),
                          hideButton: data.signedIn && data.status == null,
                          onClaim: () => _claim(card.kind),
                        ),
                        const SizedBox(height: 14),
                      ],
                    if (banner != null)
                      Panel(
                        border: AppColors.gold.withValues(alpha: 0.35),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          const Icon(Icons.auto_awesome_rounded, size: 16, color: AppColors.gold),
                          const SizedBox(width: 8),
                          Flexible(child: Text(banner, textAlign: TextAlign.center, style: AppTheme.body(13.5, weight: FontWeight.w700, color: AppColors.goldLight))),
                        ]),
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Text(text, style: AppTheme.body(13, weight: FontWeight.w600, color: color, height: 1.35)),
      );
}

class _CardView extends StatelessWidget {
  const _CardView({
    required this.card,
    required this.busy,
    required this.disabled,
    required this.error,
    required this.justClaimed,
    required this.hideButton,
    required this.onClaim,
  });

  final DealCard card;
  final bool busy;
  final bool disabled;
  final String? error;
  final bool justClaimed;
  final bool hideButton;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    Widget? action;
    if (justClaimed && card.buttonText == null) {
      action = Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.check_circle_rounded, color: AppColors.mint, size: 18),
        const SizedBox(width: 8),
        Flexible(child: Text(kDealClaimedText, style: AppTheme.body(13.5, weight: FontWeight.w700, color: AppColors.mint))),
      ]);
    } else if (card.signUp) {
      action = Text(kDealSignUpText, textAlign: TextAlign.center, style: AppTheme.body(13, weight: FontWeight.w800, color: AppColors.gold));
    } else if (card.buttonText != null && !hideButton) {
      action = PrimaryButton(label: card.buttonText!, gold: true, loading: busy, onPressed: disabled ? null : onClaim);
    } else if (card.doneNote != null) {
      action = Text(card.doneNote!, textAlign: TextAlign.center, style: AppTheme.body(12, weight: FontWeight.w800, color: AppColors.muted));
    }

    return Panel(
      gradient: card.ready ? AppColors.heroGradient : null,
      border: card.ready ? AppColors.gold.withValues(alpha: 0.75) : Colors.white.withValues(alpha: 0.1),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: card.ready ? AppColors.goldGradient : null,
              color: card.ready ? null : Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(_icons[card.kind], color: card.ready ? const Color(0xFF1A1200) : AppColors.gold, size: 22),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: Colors.white.withValues(alpha: 0.18))),
            child: Text(card.tag.toUpperCase(), style: AppTheme.body(10, weight: FontWeight.w800, color: AppColors.muted)),
          ),
        ]),
        const SizedBox(height: 14),
        Text(card.title, style: AppTheme.body(16, weight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(card.amountText, style: AppTheme.display(34, color: AppColors.goldLight)),
        const SizedBox(height: 2),
        Text(card.caption, style: AppTheme.body(13.5, weight: FontWeight.w600, color: card.ready ? AppColors.mint : AppColors.muted)),
        const SizedBox(height: 8),
        Text(card.footer, style: AppTheme.body(12, color: AppColors.muted)),
        if (action != null) ...[const SizedBox(height: 14), action],
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, textAlign: TextAlign.center, style: AppTheme.body(12, weight: FontWeight.w600, color: AppColors.danger)),
        ],
      ]),
    );
  }
}

// ─── Reminder dialog (same rules as the website pop-up) ───────────────────────

String _memoryKey(String userId) => 'dazzling-deals:announced:$userId';

Future<ReminderMemory?> _readMemory(String userId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_memoryKey(userId));
    if (raw == null) return null;
    final j = jsonDecode(raw);
    if (j is! Map) return null;
    final keys = j['keys'] is List ? (j['keys'] as List).whereType<String>().toList() : <String>[];
    return ReminderMemory(keys: keys, level: j['level'] is num ? (j['level'] as num).toInt() : null);
  } catch (_) {
    return null;
  }
}

Future<void> _writeMemory(String userId, ReminderMemory memory) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_memoryKey(userId), jsonEncode({'keys': memory.keys, 'level': memory.level}));
  } catch (_) {
    // Storage unavailable: the dialog may show again later.
  }
}

bool _dialogOpen = false;

/// Shows one dialog for every deal that just became claimable (and a level-up note). Called
/// when the Home tile loads and whenever it refreshes (for example after a deposit approval).
Future<void> maybeShowDealReminders(BuildContext context) async {
  final userId = Session.instance.userId;
  if (userId == null || _dialogOpen) return;
  Map<String, dynamic> d;
  try {
    d = await ApiClient.instance.get('/api/dazzling-deals/reminders');
  } catch (_) {
    return;
  }
  final reminders = listOf(d['reminders']).map(DealReminder.fromJson).toList();
  final plan = planReminders(await _readMemory(userId), reminders, numOf(d['level']).toInt());
  await _writeMemory(userId, plan.next);
  if ((plan.show.isEmpty && plan.levelUp == null) || !context.mounted) return;
  _dialogOpen = true;
  try {
    await showAppPopup<void>(context, builder: (ctx) => _ReminderDialog(plan: plan));
  } finally {
    _dialogOpen = false;
  }
}

class _ReminderDialog extends StatefulWidget {
  const _ReminderDialog({required this.plan});
  final ReminderPlan plan;

  @override
  State<_ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<_ReminderDialog> {
  final Map<String, String> _errors = {};
  final Set<String> _done = {};
  String? _busy;

  Future<void> _claim(DealReminder r) async {
    setState(() => _busy = r.key);
    final error = await claimDeal(r.kind);
    if (!mounted) return;
    setState(() {
      _busy = null;
      if (error == null) {
        _done.add(r.key);
      } else {
        _errors[r.key] = error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 22),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(plan.show.isNotEmpty ? 'Your rewards are ready!' : 'You levelled up!', style: AppTheme.display(20, color: AppColors.goldLight)),
        if (plan.levelUp != null) ...[
          const SizedBox(height: 10),
          _Note(text: 'You reached Level ${plan.levelUp}. A bigger loyalty gift is waiting.', color: AppColors.mint),
        ],
        for (final r in plan.show) ...[
          const SizedBox(height: 12),
          Panel(
            border: AppColors.gold.withValues(alpha: 0.4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(r.title, style: AppTheme.body(14.5, weight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text('${r.reason}: ${dealMoney(r.amount)}', style: AppTheme.body(12.5, color: AppColors.muted)),
              const SizedBox(height: 10),
              if (_done.contains(r.key))
                Text(kDealClaimedText, textAlign: TextAlign.center, style: AppTheme.body(13, weight: FontWeight.w700, color: AppColors.mint))
              else
                PrimaryButton(label: 'Claim ${dealMoney(r.amount)}', gold: true, loading: _busy == r.key, onPressed: _busy != null ? null : () => _claim(r)),
              if (_errors[r.key] != null) ...[
                const SizedBox(height: 6),
                Text(_errors[r.key]!, textAlign: TextAlign.center, style: AppTheme.body(12, color: AppColors.danger)),
              ],
            ]),
          ),
        ],
      ]),
    );
  }
}

// ─── Home tile ────────────────────────────────────────────────────────────────

/// The Dazzling Deals tile on the Home tab, with a dot when something can be claimed.
class DealsBanner extends StatefulWidget {
  const DealsBanner({super.key, this.onPlay});
  final VoidCallback? onPlay;

  @override
  State<DealsBanner> createState() => DealsBannerState();
}

class DealsBannerState extends State<DealsBanner> {
  static const _refreshEvery = Duration(seconds: 45);
  DealsData? _data;
  Timer? _timer;
  bool _loading = false;
  StreamSubscription<String>? _live;

  @override
  void initState() {
    super.initState();
    _live = LiveSignals.instance.events.listen((_) => reload());
    reload();
    _timer = Timer.periodic(_refreshEvery, (_) => reload());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _live?.cancel();
    super.dispose();
  }

  /// Also called by the Home tab's pull-to-refresh.
  Future<void> reload() async {
    if (_loading) return;
    _loading = true;
    try {
      final data = await fetchDeals();
      if (mounted && _data?.signature != data.signature) setState(() => _data = data);
      if (mounted && data.signedIn) unawaited(maybeShowDealReminders(context));
    } catch (_) {
      // Keep showing the last answer.
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final cards = data == null ? const <DealCard>[] : buildDealCards(data.settings, data.signedIn ? data.status : null);
    if (data != null && cards.isEmpty) return const SizedBox.shrink();
    final ready = cards.where((c) => c.ready).toList();
    final headline = ready.isEmpty
        ? 'Weekly cashback, level gifts, daily payback and a monthly payout.'
        : ready.length == 1
            ? 'Your ${ready.first.title} is ready to claim!'
            : '${ready.length} Dazzling Deals are ready to claim!';
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Panel(
        gradient: AppColors.heroGradient,
        border: AppColors.gold.withValues(alpha: ready.isNotEmpty ? 0.7 : 0.35),
        padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
        onTap: () {
          HapticFeedback.selectionClick();
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => DealsScreen(onPlay: widget.onPlay))).then((_) => reload());
        },
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(gradient: AppColors.goldGradient, borderRadius: BorderRadius.circular(15)),
              child: const Icon(Icons.local_offer_rounded, color: Color(0xFF1A1200), size: 24),
            ),
            if (ready.isNotEmpty)
              Positioned(
                right: -2,
                top: -2,
                child: Container(width: 12, height: 12, decoration: const BoxDecoration(color: AppColors.mint, shape: BoxShape.circle)),
              ),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Dazzling Deals', style: AppTheme.display(16, color: AppColors.goldLight), maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 3),
              Text(headline, style: AppTheme.body(12.5, color: ready.isNotEmpty ? AppColors.mint : AppColors.muted, height: 1.35), maxLines: 2, overflow: TextOverflow.ellipsis),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.gold),
        ]),
      ),
    );
  }
}

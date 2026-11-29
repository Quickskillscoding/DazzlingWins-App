import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Last good server answers kept on the phone, so screens draw instantly on the next open and
/// refresh in the background (stale-while-revalidate). Only display data is stored here, never
/// tokens or passwords. Player data is wiped on sign-out ([clearPlayer]).
class DiskCache {
  DiskCache._();

  static const _prefix = 'dw_cache_v1:';

  /// Keys holding one player's data (wiped on sign-out). Others are public site data.
  static const playerKeys = {'wallet', 'profile'};

  static SharedPreferences? _prefs;
  static Future<SharedPreferences> _p() async => _prefs ??= await SharedPreferences.getInstance();

  static Future<Map<String, dynamic>?> read(String key) async {
    try {
      final raw = (await _p()).getString('$_prefix$key');
      if (raw == null) return null;
      final v = jsonDecode(raw);
      return v is Map<String, dynamic> ? v : null;
    } catch (_) {
      return null; // a damaged entry is just a cache miss
    }
  }

  static Future<void> write(String key, Map<String, dynamic> value) async {
    try {
      await (await _p()).setString('$_prefix$key', jsonEncode(value));
    } catch (_) {
      // Storage full or unavailable: the app still works from the network.
    }
  }

  static Future<void> clearPlayer() async {
    try {
      final p = await _p();
      for (final k in playerKeys) {
        await p.remove('$_prefix$k');
      }
    } catch (_) {}
  }
}

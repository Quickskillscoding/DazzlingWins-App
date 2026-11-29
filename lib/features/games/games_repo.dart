import 'dart:async';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../core/api.dart';
import '../../core/config.dart';
import '../../core/disk_cache.dart';

/// The site's playable brand games (/api/app/games). The last list is kept on the phone, so the
/// game cards draw instantly; the network answer replaces it in the background.
class GamesRepo {
  GamesRepo._();
  static final GamesRepo instance = GamesRepo._();

  List<Map<String, dynamic>>? _cache;
  Future<List<Map<String, dynamic>>>? _loading;
  bool _freshThisRun = false;

  Future<List<Map<String, dynamic>>> load({bool force = false}) async {
    if (!force && _cache != null) {
      if (!_freshThisRun) unawaited(_fetch().catchError((Object _) => _cache!));
      return _cache!;
    }
    if (!force) {
      final saved = await DiskCache.read('games');
      final list = saved == null ? null : listOf(saved['games']);
      if (list != null && list.isNotEmpty) {
        _cache = list;
        unawaited(_fetch().catchError((Object _) => list));
        return list;
      }
    }
    return _fetch();
  }

  Future<List<Map<String, dynamic>>> _fetch() {
    return _loading ??= ApiClient.instance.get('/api/app/games', auth: false).then((d) {
      _cache = listOf(d['games']);
      _freshThisRun = true;
      unawaited(DiskCache.write('games', d));
      return _cache!;
    }).whenComplete(() => _loading = null);
  }

  String titleFor(String slug) {
    final hit = _cache?.where((g) => g['slug'] == slug);
    return hit == null || hit.isEmpty ? slug : strOf(hit.first['title'], slug);
  }
}

/// Downloads every game card picture into the same on-phone image cache the cards read from,
/// so the games grid draws without empty boxes. Pictures already cached are not downloaded again.
Future<void> warmGameCards(List<Map<String, dynamic>> games) async {
  final cache = DefaultCacheManager();
  final urls = games.map((g) => strOf(g['thumbnail'])).where((t) => t.isNotEmpty).map(AppConfig.asset).toList();
  // A few at a time: fast on good networks without choking a weak one.
  for (var i = 0; i < urls.length; i += 6) {
    await Future.wait(urls.skip(i).take(6).map((u) async {
      try {
        if (await cache.getFileFromCache(u) == null) await cache.downloadFile(u);
      } catch (_) {
        // The card shows its placeholder and retries when drawn.
      }
    }));
  }
}

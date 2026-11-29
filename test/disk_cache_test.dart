import 'package:dazzlingwins/core/disk_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('saves and reads back a server answer', () async {
    await DiskCache.write('games', {'games': [{'slug': 'orion-star'}]});
    final back = await DiskCache.read('games');
    expect((back!['games'] as List).first['slug'], 'orion-star');
  });

  test('a missing or damaged entry is just a miss', () async {
    expect(await DiskCache.read('nothing'), isNull);
    final p = await SharedPreferences.getInstance();
    await p.setString('dw_cache_v1:broken', '{not json');
    expect(await DiskCache.read('broken'), isNull);
  });

  test('sign-out wipes the player data but keeps public site data', () async {
    await DiskCache.write('wallet', {'currentWallet': 5});
    await DiskCache.write('profile', {'fullName': 'A'});
    await DiskCache.write('games', {'games': []});
    await DiskCache.clearPlayer();
    expect(await DiskCache.read('wallet'), isNull);
    expect(await DiskCache.read('profile'), isNull);
    expect(await DiskCache.read('games'), isNotNull);
  });
}

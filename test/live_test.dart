import 'package:dazzlingwins/core/live.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('live fallback counters (same as the website)', () {
    test('first read announces nothing', () {
      expect(liveEventsFromStamps(null, const LiveStamps(player: 4, site: 2)), isEmpty);
    });
    test('player change refreshes the wallet, plus requests when that was the last event', () {
      const prev = LiveStamps(player: 4, site: 2);
      expect(liveEventsFromStamps(prev, const LiveStamps(player: 5, site: 2, playerEvent: 'wallet-changed')), ['wallet-changed']);
      expect(liveEventsFromStamps(prev, const LiveStamps(player: 6, site: 2, playerEvent: 'request-changed')), ['wallet-changed', 'request-changed']);
    });
    test('site change refreshes the deals; nothing moved means nothing', () {
      const prev = LiveStamps(player: 4, site: 2);
      expect(liveEventsFromStamps(prev, const LiveStamps(player: 4, site: 3)), ['site-changed']);
      expect(liveEventsFromStamps(prev, const LiveStamps(player: 4, site: 2)), isEmpty);
    });
    test('reads the server answer', () {
      final s = LiveStamps.fromJson({'player': 7, 'site': 1, 'playerEvent': 'request-changed'});
      expect(s.player, 7);
      expect(s.playerEvent, 'request-changed');
    });
  });
}

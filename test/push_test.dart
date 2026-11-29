import 'package:dazzlingwins/core/push.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chat pushes open Live Chat; others open the home screen', () {
    expect(isChatPath('/?chat=help'), isTrue);
    expect(isChatPath('/?chat=support'), isTrue);
    expect(isChatPath('/'), isFalse);
    expect(isChatPath('/dazzling-deals'), isFalse);
    expect(isChatPath(null), isFalse);
    expect(isChatPath(''), isFalse);
  });

  test('the channel id matches the server (lib/fcm-server.ts FCM_CHANNEL_ID)', () {
    expect(pushChannelId, 'dw_alerts');
  });
}

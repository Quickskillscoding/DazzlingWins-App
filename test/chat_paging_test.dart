import 'package:flutter_test/flutter_test.dart';
import 'package:dazzlingwins/features/chat/chat_models.dart';

ChatMessage msg(int i) => ChatMessage(
      id: 'm${i.toString().padLeft(5, '0')}',
      senderRole: 'user',
      body: '#$i',
      createdAt: DateTime.utc(2026, 1, 1).add(Duration(seconds: i)),
    );

void main() {
  test('a refresh of the newest page keeps older pages already loaded', () {
    final local = [for (var i = 0; i < 300; i++) msg(i)];
    final page = [for (var i = 200; i <= 300; i++) msg(i)];
    final merged = mergeNewestPage(local, page, true);
    expect(merged.length, 301);
    expect(merged.first.id, 'm00000');
    expect(merged.last.id, 'm00300');
  });

  test('when the page is the whole chat it replaces what is shown', () {
    final merged = mergeNewestPage([msg(1), msg(2)], [msg(2)], false);
    expect(merged.map((m) => m.id), ['m00002']);
  });

  test('a message deleted inside the newest page disappears', () {
    final local = [for (var i = 0; i < 150; i++) msg(i)];
    final page = [for (var i = 50; i < 150; i++) if (i != 120) msg(i)];
    final merged = mergeNewestPage(local, page, true);
    expect(merged.any((m) => m.id == 'm00120'), isFalse);
    expect(merged.length, 149);
  });

  test('an older page is added in front, in order, without duplicates', () {
    final merged = prependOlderPage([msg(5), msg(6)], [msg(3), msg(4), msg(5)]);
    expect(merged.map((m) => m.id), ['m00003', 'm00004', 'm00005', 'm00006']);
  });
}

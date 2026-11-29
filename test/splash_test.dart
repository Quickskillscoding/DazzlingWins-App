import 'package:dazzlingwins/features/splash/splash_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the title is DAZZLINGWINS with no logo text', () {
    expect(splashWords.map((w) => w.$1).join(), 'DAZZLINGWINS');
  });

  test('letters enter in order and every one finishes by the end of the intro', () {
    const count = 12;
    var last = -1.0;
    for (var i = 0; i < count; i++) {
      final (from, to) = letterWindow(i, count);
      expect(from, greaterThan(last));
      expect(from, greaterThanOrEqualTo(0));
      expect(to, lessThanOrEqualTo(1));
      expect(to, greaterThan(from));
      last = from;
    }
    expect(letterWindow(count - 1, count).$2, 1.0);
    expect(letterWindow(0, 1), (0.0, 0.42));
  });
}

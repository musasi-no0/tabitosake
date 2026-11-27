import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:tabitosake/data/visit_status.dart';

void main() {
  test('地図の色は一番上の段階で決まる', () {
    expect(VisitStatus.top({}), isNull);
    expect(
      VisitStatus.top({VisitStatus.passed, VisitStatus.stayed}),
      VisitStatus.stayed,
    );
    expect(
      VisitStatus.top({VisitStatus.lived, VisitStatus.walked}),
      VisitStatus.lived,
    );
  });

  test('色文字列', () {
    // 配色は変わるので、決まった色で確かめる
    expect(cssColor(const Color(0xFF1B5E9E)), '#1b5e9e');
  });
}

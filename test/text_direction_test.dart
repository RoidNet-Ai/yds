// The direction helper, held to the cases the screens depend on.
//
// Exam content is not always in the UI's language: an English question inside an
// Arabic screen is laid out by the paragraph direction unless the run is isolated,
// which is what puts a full stop at the wrong end of the line. These cases pin the
// two decisions that make that work - which direction a string's own text asks for,
// and when a run is isolated - so a change to the helper is visible as a failing
// case rather than as a screen someone has to notice.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:yds/core/l10n/text_direction.dart';

void main() {
  test('the first strong character decides the direction', () {
    expect(strongDirectionOf('Hello'), TextDirection.ltr);
    expect(strongDirectionOf('مرحبا'), TextDirection.rtl);
    expect(
      strongDirectionOf('123 - 45'),
      isNull,
      reason: 'no letters, no opinion',
    );
  });

  test('a run is isolated only when it disagrees with the paragraph', () {
    expect(isolateRun('Hello.', TextDirection.rtl), '\u2066Hello.\u2069');
    expect(isolateRun('مرحبا', TextDirection.ltr), '\u2067مرحبا\u2069');
    expect(
      isolateRun('Hello.', TextDirection.ltr),
      'Hello.',
      reason: 'same direction as the paragraph needs no isolate',
    );
    expect(
      isolateRun('2026', TextDirection.rtl),
      '2026',
      reason: 'digits carry no direction',
    );
  });
}

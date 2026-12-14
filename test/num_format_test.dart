import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yds/core/l10n/num_format.dart';

void main() {
  test('an amount keeps its decimals, with the language separator', () {
    expect(formatDecimal('tr', 149.9), '149,90');
    expect(formatDecimal('ar', 149.9), '149,90');
    expect(formatDecimal('en', 149.9), '149.90');
    expect(formatDecimal('tr', 13), '13,00');
    expect(formatDecimal('en', 13), '13.00');
  });

  testWidgets('the formatted amount reaches the screen in every language', (
    tester,
  ) async {
    for (final c in {'tr': '149,90', 'ar': '149,90', 'en': '149.90'}.entries) {
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(c.key),
          home: Text(formatDecimal(c.key, 149.9)),
        ),
      );
      expect(
        find.text(c.value),
        findsOneWidget,
        reason: 'locale ${c.key} should show ${c.value}',
      );
    }
  });
}

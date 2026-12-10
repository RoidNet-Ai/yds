// The completeness guard, shared from roidnet_qa_guards: every locale carries
// every key the source language has. English is the source language here.
import 'package:flutter_test/flutter_test.dart';
import 'package:roidnet_qa_guards/string_table.dart';

import 'package:yds/core/l10n/strings.dart';

void main() {
  test('every locale carries every English key', () {
    final missing = missingKeysByLocale(Strings.table, reference: 'en');
    expect(missing, isEmpty, reason: describeGaps(missing));
  });

  test('no locale holds a blank value', () {
    final blank = blankValuesByLocale(Strings.table);
    expect(blank, isEmpty, reason: describeGaps(blank));
  });
}

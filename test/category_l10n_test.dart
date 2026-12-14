import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regression guard: the category lookup key must interpolate the id.
/// An escaped dollar made every category name fall back to English.
void main() {
  test('Strings.cat interpolates the category id', () {
    final src = File('lib/core/l10n/strings.dart').readAsStringSync();
    expect(
      src.contains(r"'cat_\$id'"),
      isFalse,
      reason: 'escaped dollar makes cat() always fall back',
    );
    expect(src.contains(r"'cat_$id'"), isTrue);
  });
}

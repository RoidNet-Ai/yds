import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yds/core/l10n/strings.dart';

/// Guards against template leftovers: other apps' names, CDL/FMCSA text,
/// dead category keys and categories that fall back to English.
void main() {
  final table = Strings.table;
  final appName = table['en']!['appName']!;
  final foreign = <String>[
    'Polis Akademisi',
    'ACT Prep',
    'Accuplacer',
    'TABC',
    'MDCAT',
    'IELTS',
    'CPNS',
    'RTO Exam',
    'CDL',
    'FMCSA',
    'cleaning rotation',
    'home cleaning',
    'تنظيف البيت',
    'house cleaning',
  ].where((n) => !appName.contains(n) && !n.contains(appName)).toList();
  final ids =
      ((jsonDecode(File('assets/questions/manifest.json').readAsStringSync())
                  as Map)['categories']
              as List)
          .map((c) => (c as Map)['id'] as String)
          .toSet();

  test('no other app name or CDL text in any locale', () {
    for (final loc in table.entries) {
      for (final e in loc.value.entries) {
        for (final n in foreign) {
          expect(
            e.value.contains(n),
            isFalse,
            reason: '${loc.key}/${e.key} mentions $n',
          );
        }
      }
    }
  });

  test('appName is set in every locale', () {
    for (final loc in table.entries) {
      expect(loc.value['appName'], isNotNull, reason: loc.key);
    }
  });

  test('category keys match the real categories in every locale', () {
    for (final loc in table.entries) {
      final keys = loc.value.keys.where((k) => k.startsWith('cat_'));
      for (final k in keys) {
        expect(
          ids.contains(k.substring(4)),
          isTrue,
          reason: '${loc.key}/$k is a dead category key',
        );
      }
      if (loc.key == 'en') continue;
      for (final id in ids) {
        expect(
          loc.value.containsKey('cat_$id'),
          isTrue,
          reason: '${loc.key} is missing cat_$id',
        );
      }
    }
  });
}

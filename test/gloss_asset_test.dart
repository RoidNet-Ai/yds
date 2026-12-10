import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the Arabic gloss file itself: every entry is a record with a term and
/// a gloss, the gloss is Arabic, it is short enough for a one-line slot, and
/// every key is a question that exists in the bank.
void main() {
  final ids = <String>{};
  for (final f in Directory('assets/questions')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json') && !f.path.contains('/i18n/'))) {
    final d = jsonDecode(f.readAsStringSync());
    final qs = d is List ? d : (d['questions'] as List? ?? const []);
    for (final q in qs) {
      ids.add((q as Map)['id'] as String);
    }
  }

  final glossed = <String, int>{};
  final arabic = RegExp('[\u0600-\u06FF]');
  final latin = RegExp('[A-Za-z]');

  test('every gloss entry is a term and an Arabic gloss', () {
    for (final f in Directory('assets/questions/i18n')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))) {
      final lang = f.uri.pathSegments.last.replaceAll('.json', '');
      final map = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      glossed[lang] = map.length;
      for (final e in map.entries) {
        final v = e.value as Map<String, dynamic>;
        final term = v['term'] as String;
        final gloss = v['gloss'] as String;
        expect(ids.contains(e.key), isTrue, reason: '${e.key} is not a question');
        expect(term.trim(), isNotEmpty, reason: e.key);
        expect(gloss.trim(), isNotEmpty, reason: e.key);
        expect(latin.hasMatch(gloss), isFalse,
            reason: '${e.key}: the gloss is not in the reader language: $gloss');
        expect(arabic.hasMatch(gloss), isTrue, reason: e.key);
        expect(gloss.split(RegExp(r'\s+')).length <= 9, isTrue,
            reason: '${e.key}: gloss is longer than a one-line slot: $gloss');
      }
    }
  });

  test('the progress count is printed', () {
    for (final e in glossed.entries) {
      // ignore: avoid_print
      print('glosses in ${e.key}: ${e.value}');
    }
    expect(glossed['ar'], isNotNull);
  });
}

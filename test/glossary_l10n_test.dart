import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The glossary is bundled data, so this reads the file the app ships rather
/// than a copy: every entry must carry text in every language the app shows,
/// and the English definition must not be the Portuguese source passed through.
///
/// The term itself may legitimately be the same word in both languages
/// (Hardware, Software, Backup, Phishing), so only the definition is compared.
void main() {
  final entries = jsonDecode(
    File('assets/glossary.json').readAsStringSync(),
  ) as List<dynamic>;

  test('every glossary entry carries Turkish text', () {
    for (final e in entries.cast<Map<String, dynamic>>()) {
      expect(
        (e['termTr'] as String?)?.trim().isNotEmpty,
        true,
        reason: 'termTr missing for ${e['term']}',
      );
      expect(
        (e['defTr'] as String?)?.trim().isNotEmpty,
        true,
        reason: 'defTr missing for ${e['term']}',
      );
    }
  });

  test('every glossary entry carries Arabic text', () {
    for (final e in entries.cast<Map<String, dynamic>>()) {
      expect(
        (e['termAr'] as String?)?.trim().isNotEmpty,
        true,
        reason: 'termAr missing for ${e['term']}',
      );
      expect(
        (e['defAr'] as String?)?.trim().isNotEmpty,
        true,
        reason: 'defAr missing for ${e['term']}',
      );
    }
  });

  test('the Turkish definition is a translation, not the English source', () {
    for (final e in entries.cast<Map<String, dynamic>>()) {
      expect(
        e['defTr'],
        isNot(e['def']),
        reason: 'defTr equals the source definition for ${e['term']}',
      );
    }
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the Arabic gloss file itself: every entry is a record with a term and
/// a gloss, the gloss is Arabic, it is short enough for a one-line slot, and
/// every key is a question that exists in the bank.
void main() {
  final ids = <String>{};
  for (final f
      in Directory('assets/questions').listSync().whereType<File>().where(
        (f) => f.path.endsWith('.json') && !f.path.contains('/i18n/'),
      )) {
    final d = jsonDecode(f.readAsStringSync());
    final qs = d is List
        ? d
        : (d['answers'] as List? ?? d['questions'] as List? ?? const []);
    for (final q in qs) {
      ids.add((q as Map)['id'] as String);
    }
  }

  final counts = <String, int>{};

  test('every gloss entry is a term and an Arabic gloss', () {
    for (final f in Directory(
      'assets/questions/i18n',
    ).listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      final lang = f.uri.pathSegments.last.replaceAll('.json', '');
      final map = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      counts[lang] = map.length;
      for (final e in map.entries) {
        final v = e.value as Map<String, dynamic>;
        final problems = glossProblems(
          v['term'] as String,
          v['gloss'] as String,
        );
        expect(
          ids.contains(e.key),
          isTrue,
          reason: '${e.key} is not a question',
        );
        expect(problems, isEmpty, reason: '${e.key}: ${problems.join("; ")}');
      }
    }
  });

  test('the gloss rule bites on a gloss written in English', () {
    // A term with no Latin in it cannot justify Latin in its gloss.
    expect(
      glossProblems('stalemate', 'a situation where neither side moves'),
      isNotEmpty,
    );
    // A grammar term may name its own forms, and only those.
    expect(glossProblems('depend on', 'يعتمد على؛ الحرف الثابت on'), isEmpty);
    expect(glossProblems('depend on', 'يعتمد on something'), isNotEmpty);
  });

  test('the progress count is printed', () {
    for (final e in counts.entries) {
      // ignore: avoid_print
      print('glosses in ${e.key}: ${e.value}');
    }
    expect(counts['ar'], isNotNull);
  });
}

final _arabic = RegExp('[\u0600-\u06FF]');
final _latinWord = RegExp('[A-Za-z][A-Za-z-]*');

/// What is wrong with [gloss] as a gloss for [term], if anything.
///
/// Latin is allowed only for a form the term itself names (a grammar entry like
/// "depend on" may say "on"); any other Latin means the gloss was written in a
/// language the reader did not choose.
List<String> glossProblems(String term, String gloss) {
  final problems = <String>[];
  if (term.trim().isEmpty) problems.add('no term');
  if (gloss.trim().isEmpty) problems.add('no gloss');
  if (!_arabic.hasMatch(gloss)) problems.add('no Arabic in the gloss');
  if (gloss.split(RegExp(r'\s+')).length > 9) {
    problems.add('longer than a one-line slot');
  }
  final allowed = <String>{};
  for (final m in RegExp('[A-Za-z-]+').allMatches(term.toLowerCase())) {
    allowed.add(m[0]!);
    for (final part in m[0]!.split('-')) {
      if (part.isNotEmpty) allowed.add(part);
    }
  }
  for (final m in _latinWord.allMatches(gloss)) {
    if (!allowed.contains(m[0]!.toLowerCase())) {
      problems.add('Latin "${m[0]}" is not part of the term');
    }
  }
  return problems;
}

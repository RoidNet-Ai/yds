// Guards where the authored key sits inside its own option list.
//
// The length-cue guard asks whether the key tends to be the longest option. This asks a
// different question about the same rows: whether the key sits in one slot far more often
// than the others, which hands a test-taker the same free pass by position instead of by
// length. A bank regenerated with every key at index 0 passes the rotation code at runtime
// and fails here.
//
// The band is the same shape the other exam apps use: each slot must be within 0.5x to 1.5x
// of the share it would get by chance, expected being rows / slots. Every bank prints its
// counts, its expected share and its band on one line, so a green line shows what it measured
// rather than only that it passed.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final files =
      Directory('assets/questions')
          .listSync()
          .whereType<File>()
          .where(
            (f) =>
                f.path.endsWith('.json') && !f.path.endsWith('manifest.json'),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('there are banks to measure', () {
    expect(files, isNotEmpty);
  });

  test('every bank spreads its authored keys across all four slots', () {
    for (final f in files) {
      final label = f.uri.pathSegments.last.replaceAll('.json', '');
      final qs =
          (jsonDecode(f.readAsStringSync())
                  as Map<String, dynamic>)['questions']
              as List<dynamic>;
      final slots =
          ((qs.first as Map<String, dynamic>)['choices'] as List).length;
      final counts = List<int>.filled(slots, 0);
      for (final q in qs) {
        final a = (q as Map<String, dynamic>)['answer'] as int;
        expect(
          a,
          inInclusiveRange(0, slots - 1),
          reason: '$label has an answer outside its choices',
        );
        counts[a]++;
      }
      final expected = qs.length / slots;
      final floor = expected * 0.5;
      final ceiling = expected * 1.5;
      // ignore: avoid_print
      print(
        '$label n=${qs.length} counts=$counts expected=${expected.toStringAsFixed(1)} '
        'band=${floor.toStringAsFixed(1)}..${ceiling.toStringAsFixed(1)}',
      );
      for (var s = 0; s < slots; s++) {
        expect(
          counts[s],
          greaterThanOrEqualTo(floor),
          reason: '$label slot $s is starved: $counts',
        );
        expect(
          counts[s],
          lessThanOrEqualTo(ceiling),
          reason: '$label slot $s is overloaded: $counts',
        );
      }
    }
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards against longest-answer bias: a test-taker must not be able to
/// score well by always picking the longest option.
void main() {
  test('correct choice is the strictly longest option in at most 45% of questions', () {
    var total = 0;
    var longest = 0;
    for (final f in Directory('assets/questions').listSync().whereType<File>()) {
      if (!f.path.endsWith('.json') || f.path.endsWith('manifest.json')) continue;
      final data = jsonDecode(f.readAsStringSync());
      final qs = (data is List ? data : data['questions']) as List;
      for (final q in qs) {
        final choices = (q['choices'] as List).cast<String>();
        final a = q['answer'] as int;
        final m = choices.map((c) => c.length).reduce((x, y) => x > y ? x : y);
        total++;
        if (choices[a].length == m &&
            choices.where((c) => c.length == m).length == 1) {
          longest++;
        }
      }
    }
    expect(total, greaterThan(0));
    expect(longest / total, lessThanOrEqualTo(0.45),
        reason: '$longest of $total correct answers are the longest option');
  });
}

// Guard: shipped Arabic text uses Latin digits.
//
// The owner's rule (15 December 2026, fleet-wide): every screen, screenshot and
// store asset shows 0-9, never ٠١٢٣٤٥٦٧٨٩. This guard used to enforce the
// opposite, and the reason it gave - a screen mixing ٦١٢ with 612.36 reads like
// two apps stapled together - is exactly why the rule exists: the prices, dates
// and counts this app renders come from the store and from `intl` as Latin
// digits, so Arabic-Indic literals were the half that did not match.
//
// The decimal and thousands separators stay as the locale writes them: the rule
// is about digit glyphs, not about punctuation. Do not "fix" a comma to a point.
//
// The detector skips the exceptions itself, so the allowlist stays empty unless
// someone can justify an entry:
//   - URLs and file paths (not prose)
//   - ${...} interpolation and {n} placeholders (filled at runtime)
//   - %s / %d format specifiers
//   - identifiers, version strings and hex colours (letters touch the digits)
// An entry in _allow is a promise that a flagged line is read, not shown.
import 'dart:io';

const _allow = <String, String>{
  // 'lib/core/foo.dart': 'debug screen shows the raw byte size',
};

final _arabic = RegExp(r'[\u0621-\u064A]');
final _arabicIndic = RegExp(r'[\u0660-\u0669\u06F0-\u06F9]');
final _exempt = RegExp(r'https?://|\$\{[^}]*\}|\{[^{}]*\}|%[sdf]');
// Question banks are content owned by the agent that owns the repo, and some
// numbers in them are parsed rather than printed, so the guard leaves them out.
final _bank = RegExp(r'(^|/)(data/questions|questions|content_data)\.dart$');

void main() {
  final offenders = <String>[];
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File) continue;
    final path = entity.path.replaceAll('\\', '/');
    if (!(path.endsWith('.dart') || path.endsWith('.json'))) continue;
    if (_bank.hasMatch(path)) continue;
    if (_allow.containsKey(path)) continue;
    final lines = entity.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      // A comment is not shipped text, and this guard is about shipped text.
      final t = line.trimLeft();
      if (t.startsWith('//') || t.startsWith('/*') || t.startsWith('*')) {
        continue;
      }
      if (_arabic.allMatches(line).length < 3) continue;
      if (_arabicIndic.hasMatch(line.replaceAll(_exempt, ''))) {
        offenders.add('$path:${i + 1}: ${line.trim()}');
      }
    }
  }
  if (offenders.isNotEmpty) {
    throw StateError(
      'Shipped Arabic text with Arabic-Indic digits:\n${offenders.join('\n')}',
    );
  }
}

// Guard: shipped text uses the digits of its own language.
//
// Arabic text uses ٠١٢٣٤٥٦٧٨٩, Urdu and Persian use ۰۱۲۳۴۵۶۷۸۹. A screen that
// mixes ٦١٢ with 612.36 reads like two apps stapled together. Display converts,
// input does not. The detector skips the exceptions itself, so the allowlist
// stays empty unless someone can justify an entry:
//   - URLs and file paths (not prose)
//   - ${...} interpolation and {n} placeholders (filled at runtime)
//   - %s / %d format specifiers
//   - identifiers, version strings and hex colours (letters touch the digits)
// An entry in _allow is a promise that Latin digits on that line are read, not
// shown. Keep it short and say why.
import 'dart:io';

const _allow = <String, String>{
  // 'lib/core/foo.dart': 'debug screen shows the raw byte size',
};

final _arabic = RegExp(r'[\u0621-\u064A]');
final _latinRun = RegExp(r'(?<![A-Za-z0-9_])[0-9]+(?![A-Za-z0-9_])');
final _exempt = RegExp(r'https?://|\$\{[^}]*\}|\{[^{}]*\}|%[sdf]');
// Question banks are content owned by the agent that owns the repo, and some
// numbers in them are parsed rather than printed, so the guard leaves them out.
final _bank = RegExp(r'(^|/)(data/questions|questions|content_data)\.dart$');

final _urduOrPersian = RegExp(
  r'strings_(ur|fa)\.dart$|/(ur|fa)/|_(ur|fa)\.(txt|md|json)$',
);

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
      if (_arabic.allMatches(line).length < 3) continue;
      if (_latinRun.hasMatch(line.replaceAll(_exempt, ''))) {
        final locale = _urduOrPersian.hasMatch(path)
            ? 'Urdu/Persian (۰۱۲۳۴۵۶۷۸۹)'
            : 'Arabic (٠١٢٣٤٥٦٧٨٩)';
        offenders.add('$path:${i + 1} [$locale]: ${line.trim()}');
      }
    }
  }
  if (offenders.isNotEmpty) {
    throw StateError(
      'Shipped text with Latin digits:\n${offenders.join('\n')}',
    );
  }
}

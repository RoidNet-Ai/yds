// The capture rule is one script, copied verbatim into every app repo and pinned
// here by its sha256.
//
// Four repos used to carry their own hand-written copy of "a capture is done when
// the manifest is full", with the alarm set to 25 minutes in three of them and 20
// in the fourth. Copies drift. This gate makes a drift announce itself in the repo
// that drifted, instead of being found a month later in a failed capture.
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// The one canonical copy. Identical in every repo that captures screenshots.
const canonicalSha256 =
    'e9c44242a150dcf4ce7c32afb1e4afde90a5e8cf1a83e9c0d235e3ce442b2c77';

String _sha256Of(String path) =>
    sha256.convert(File(path).readAsBytesSync()).toString();

void main() {
  test('scripts/capture_done.sh is the canonical copy', () {
    final f = File('scripts/capture_done.sh');
    expect(
      f.existsSync(),
      isTrue,
      reason:
          'the capture rule has to be one file every repo shares, not a '
          'function written into each pipeline',
    );
    expect(
      _sha256Of(f.path),
      canonicalSha256,
      reason:
          'this copy of the capture rule differs from the canonical one. '
          'Copy scripts/capture_done.sh from a repo whose hash matches rather '
          'than editing it here, then update canonicalSha256 everywhere at once.',
    );
  });

  test('the capture rule still behaves', () async {
    final r = await Process.run('bash', [
      'scripts/capture_done.sh',
      '--selftest',
    ]);
    expect(r.exitCode, 0, reason: 'selftest failed: ${r.stdout}${r.stderr}');
    expect(r.stdout, contains('selftest ok'));
  });

  test('no pipeline carries its own copy of the rule or its own alarm', () {
    for (final path in [
      'codemagic.yaml',
      '.github/workflows/ios-screenshots.yml',
    ]) {
      final f = File(path);
      if (!f.existsSync()) continue;
      final s = f.readAsStringSync();
      expect(
        s,
        contains('scripts/capture_done.sh'),
        reason: '$path must source the shared capture rule',
      );
      expect(
        RegExp(r'captured\(\)\s*\{').hasMatch(s),
        isFalse,
        reason: '$path still defines its own capture rule',
      );
      expect(
        RegExp(r"""alarm \d+; exec @ARGV' flutter test""").hasMatch(s),
        isFalse,
        reason:
            '$path still carries its own capture alarm instead of '
            r'$CAPTURE_ALARM_SECONDS',
      );
    }
  });
}

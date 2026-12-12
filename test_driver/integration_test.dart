// Host-side driver for integration_test/emulator_smoke_test.dart.
// Saves every screenshot the test takes into build/emulator_screenshots/
// so the emulator workflow can upload them as a CI artifact.
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() => integrationDriver(
      onScreenshot: (name, bytes, [args]) async {
        final file = File('build/emulator_screenshots/$name.png');
        await file.create(recursive: true);
        await file.writeAsBytes(bytes);
        return true;
      },
    );

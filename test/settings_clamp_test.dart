import 'package:flutter_test/flutter_test.dart';

import 'package:yds/core/config/app_config.dart';
import 'package:yds/core/state/app_state.dart';

void main() {
  test(
    'a stored setting outside the control list falls back to the default',
    () {
      final bad = const ProgressData().copyWith(
        themeCode: 'neon',
        localeCode: 'de',
        dailyGoal: 7,
      );
      final clean = bad.sanitized();
      expect(clean.themeCode, 'system');
      expect(clean.localeCode, 'system');
      expect(clean.dailyGoal, AppConfig.defaultDailyGoal);
    },
  );

  test('a stored class the app does not offer is kept, and shown as the first',
      () {
    final bad = const ProgressData().copyWith(targetClass: 'English');
    final clean = bad.sanitized();
    // The store is the record of what the person chose. A build that no longer
    // knows the code is the thing that is wrong, so the value is not rewritten:
    // only the display falls back.
    expect(clean.targetClass, 'English');
    expect(clean.hasKnownTargetClass, isFalse);
    expect(clean.targetClassForDisplay, AppConfig.classCodes.first);
  });

  test('a stored class the app offers is shown as it is', () {
    final good = const ProgressData().copyWith(targetClass: 'C');
    expect(good.sanitized().targetClass, 'C');
    expect(good.hasKnownTargetClass, isTrue);
    expect(good.targetClassForDisplay, 'C');
  });

  test('a stored setting the control offers is kept as it is', () {
    final good = const ProgressData().copyWith(
      themeCode: 'dark',
      localeCode: 'ar',
      dailyGoal: 30,
    );
    final clean = good.sanitized();
    expect(clean.themeCode, 'dark');
    expect(clean.localeCode, 'ar');
    expect(clean.dailyGoal, 30);
  });
}

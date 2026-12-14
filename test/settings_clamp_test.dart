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

  test('a stored class outside the class list falls back to the first one', () {
    final bad = const ProgressData().copyWith(targetClass: 'English');
    expect(bad.sanitized().targetClass, AppConfig.classCodes.first);
    final good = const ProgressData().copyWith(targetClass: 'C');
    expect(good.sanitized().targetClass, 'C');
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

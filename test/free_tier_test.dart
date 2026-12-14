import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yds/core/state/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'practice counter: exam answers do not eat the daily practice cap',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(
        overrides: [prefsProvider.overrideWithValue(prefs)],
      );
      addTearDown(c.dispose);
      final notifier = c.read(progressProvider.notifier);
      await notifier.recordAnswer('a', true);
      await notifier.recordAnswer('b', false, practice: false);
      expect(c.read(progressProvider).practiceTodayCount, 1);
      expect(c.read(progressProvider).todayCount, 2);
      // Survives a reload.
      final c2 = ProviderContainer(
        overrides: [prefsProvider.overrideWithValue(prefs)],
      );
      addTearDown(c2.dispose);
      expect(c2.read(progressProvider).practiceTodayCount, 1);
    },
  );
}

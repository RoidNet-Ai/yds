import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yds/core/state/app_state.dart';

/// A stored class code the app does not offer must not be quietly repaired.
///
/// The capture harness seeds `targetClass` in `progress_v1` and asserts, after
/// the run, that the store still equals the seed. That assertion is what caught
/// this: the seed said `Vocabulary`, the app turned it into `A` on load and
/// wrote it back, so a person whose stored value is ever unrecognised loses
/// their setting without being told - and the harness only saw a diff, not a
/// failure.
///
/// Now the load path keeps the value and fails loudly in a debug build, which
/// is the shape this test pins: the read throws, and the store still holds what
/// it held.
void main() {
  test(
    'a stored class the app does not offer is kept and rejected loudly',
    () async {
      const seed = '{"targetClass":"Vocabulary","onboarded":true}';
      SharedPreferences.setMockInitialValues({'progress_v1': seed});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [prefsProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      // Riverpod wraps a throwing build in a ProviderException; what matters is
      // that the load fails and the message names the value it refused.
      expect(
        () => container.read(progressProvider),
        throwsA(
          predicate(
            (e) => e.toString().contains(
              'stored targetClass "Vocabulary" is not one of [A, B, C]',
            ),
          ),
        ),
        reason: 'an unrecognised class code must not load quietly',
      );
      // Not repaired and not rewritten: the value is still there to be found,
      // which is what lets a store-equals-seed check see it at all.
      expect(prefs.getString('progress_v1'), seed);
    },
  );
}

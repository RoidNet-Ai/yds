// The walker must read the tab bar from the widget tree, in the app's own
// destination order, and it must stop loudly when it cannot.
//
// The old navTargets fell back to the pixel order of the bottom strip when the
// finder found nothing, and the old _rtlShell could not correct that order in
// Arabic because it was itself a Scaffold finder that resolved to nothing. That
// is how the leftmost target, settings in a mirrored bar, was read as home.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../.github/ci/shots_test.dart' as walker;

Widget shell({required bool rtl, bool withBar = true}) {
  return MaterialApp(
    home: Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        body: const Center(child: Text('a screen of the app')),
        bottomNavigationBar: withBar
            ? NavigationBar(
                selectedIndex: 0,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.auto_stories_outlined),
                    label: 'lessons',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.bookmark_outline),
                    label: 'saved',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    label: 'settings',
                  ),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final i in [
                    Icons.auto_stories_outlined,
                    Icons.bookmark_outline,
                    Icons.settings_outlined,
                  ])
                    IconButton(icon: Icon(i), onPressed: () {}),
                ],
              ),
      ),
    ),
  );
}

Offset centerOf(WidgetTester t, IconData icon) {
  for (final e in find.byType(NavigationDestination).evaluate()) {
    final d = e.widget as NavigationDestination;
    final i = d.icon;
    if (i is Icon && i.icon == icon) {
      return t.getCenter(find.byElementPredicate((x) => x == e));
    }
  }
  fail('no destination with $icon');
}

void main() {
  for (final rtl in [false, true]) {
    testWidgets('the bar resolves in the app\'s own order, rtl=$rtl', (
      t,
    ) async {
      await t.pumpWidget(shell(rtl: rtl));
      await t.pumpAndSettle();
      final tabs = walker.navTargets(t);
      expect(tabs.length, 3);
      // Element order, not left-to-right: the first destination is the first
      // target in either direction, which is the bug this pins.
      expect(tabs.first, centerOf(t, Icons.auto_stories_outlined));
      expect(tabs.last, centerOf(t, Icons.settings_outlined));
    });
  }

  testWidgets('a bar that cannot resolve stops the walk and says why', (
    t,
  ) async {
    await t.pumpWidget(shell(rtl: true, withBar: false));
    await t.pumpAndSettle();
    // Three icons sit in the bottom strip, which is exactly what the old pixel
    // fallback would have accepted as a tab bar.
    expect(walker.navTargets(t), isEmpty);
    expect(
      () => walker.requireNavTargets(t, 'tabs'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(
            contains('the tab bar did not resolve'),
            contains('0 NavigationBar widgets'),
            contains('a screen of the app'),
          ),
        ),
      ),
    );
  });
}

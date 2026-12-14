import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yds/core/l10n/strings.dart';
import 'package:yds/core/state/app_state.dart';
import 'package:yds/features/home/home_page.dart';

void main() {
  test('every locale covers every English key (no silent fallback)', () {
    final en = Strings.table['en']!;
    for (final entry in Strings.table.entries) {
      if (entry.key == 'en') continue;
      final missing = en.keys
          .where((k) => !entry.value.containsKey(k))
          .toList();
      expect(
        missing,
        isEmpty,
        reason: '${entry.key} missing: ${missing.take(5).join(', ')}',
      );
    }
  });

  testWidgets('a retained page rebuilds after a language switch', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final locale = ValueNotifier<Locale>(const Locale('en'));
    const home = HomePage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: ValueListenableBuilder<Locale>(
          valueListenable: locale,
          builder: (context, loc, child) => MaterialApp(
            locale: loc,
            supportedLocales: const [Locale('tr'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: child,
          ),
          child: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(Strings('en').t('homeGreeting')), findsOneWidget);
    locale.value = const Locale('tr');
    await tester.pumpAndSettle();
    expect(find.text(Strings('tr').t('homeGreeting')), findsOneWidget);
  });
}

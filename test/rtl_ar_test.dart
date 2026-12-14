// RTL check for the Arabic UI. Run with AR_GOLDENS=1 --update-goldens to write
// test/screenshots/ar_settings.png and ar_home.png for visual review.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yds/core/state/app_state.dart';
import 'package:yds/core/theme/app_theme.dart';
import 'package:yds/features/home/home_page.dart';
import 'package:yds/features/settings/settings_page.dart';

Future<void> _fonts() async {
  Future<ByteData> b(String p) =>
      Future.value(File(p).readAsBytesSync().buffer.asByteData());
  await (FontLoader('Roboto')
        ..addFont(b('test/fonts/Roboto-Regular.ttf'))
        ..addFont(b('test/fonts/Roboto-Bold.ttf')))
      .load();
  await (FontLoader('NotoNaskh')
        ..addFont(b('test/fonts/NotoNaskhArabic-Regular.ttf'))
        ..addFont(b('test/fonts/NotoNaskhArabic-Bold.ttf')))
      .load();
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(b(icons.path))).load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final page in ['settings', 'home']) {
    testWidgets('Arabic $page renders right-to-left', (tester) async {
      await _fonts();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final t = AppTheme.build(Brightness.light);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [prefsProvider.overrideWithValue(prefs)],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: t.copyWith(
              textTheme: t.textTheme.apply(
                fontFamilyFallback: const ['NotoNaskh'],
              ),
            ),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('tr'), Locale('en'), Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: page == 'settings' ? const SettingsPage() : const HomePage(),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 2)),
      );
      await tester.pumpAndSettle();
      final ctx = tester.element(find.byType(Scaffold).first);
      expect(Directionality.of(ctx), TextDirection.rtl);
      if (Platform.environment['AR_GOLDENS'] == '1') {
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('screenshots/ar_$page.png'),
        );
      }
    });
  }
}

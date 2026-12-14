// Emulator smoke test: boots the real app widget tree on a device and
// walks the free-tier gate end to end — Home bank locks, the Practice
// daily counter and rewarded-video entry, and the paywall reached from
// Settings. Run by .github/workflows/emulator_test.yml via flutter drive,
// which also saves the screenshots as CI artifacts.
//
// No production keys are involved: the debug build carries Google's test
// AdMob ids, and billing is overridden with a configured-but-not-Pro state
// carrying a fake offering (the same pattern as test/paywall_shot_test.dart),
// so the gate is on and the paywall renders its plans without RevenueCat.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yds/app.dart';
import 'package:yds/core/billing/billing.dart';
import 'package:yds/core/state/app_state.dart';

class _FakeBilling extends BillingNotifier {
  _FakeBilling(this._state);
  final BillingState _state;
  @override
  BillingState build() => _state;
}

Package _pkg(String id, double price, String priceString) => Package(
  id,
  PackageType.custom,
  StoreProduct(id, 'd', id, price, priceString, 'TRY'),
  PresentedOfferingContext('default', null, null),
);

Future<void> _waitFor(WidgetTester tester, Finder finder, String what) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 500));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for $what');
}

Future<void> _shot(
  IntegrationTestWidgetsFlutterBinding binding,
  WidgetTester tester,
  String name,
) async {
  await tester.pump(const Duration(milliseconds: 400));
  await binding.takeScreenshot(name);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('free-tier gate: home locks, practice counter, paywall', (
    tester,
  ) async {
    // A returning free user: onboarding and disclaimer already done,
    // English UI, no cached Pro entitlement.
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setString(
      'progress_v1',
      jsonEncode({
        'onboarded': true,
        'disclaimerAccepted': true,
        'localeCode': 'en',
        'themeCode': 'light',
        'welcomeShown': true,
        'firstPaywallShown': true,
      }),
    );

    final offering = Offering('default', 'default', const <String, Object>{}, [
      _pkg('pro_weekly', 99.99, 'TRY 99.99'),
      _pkg('pro_monthly', 199.99, 'TRY 199.99'),
      _pkg('pro_yearly', 1499.99, 'TRY 1,499.99'),
      _pkg('pro_lifetime', 2999.99, 'TRY 2,999.99'),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          billingProvider.overrideWith(
            () =>
                _FakeBilling(BillingState(configured: true, current: offering)),
          ),
        ],
        child: const CdlPrepApp(),
      ),
    );

    // Android screenshots need the Flutter surface converted once.
    await binding.convertFlutterSurfaceToImage();

    // --- Home: app boots past onboarding, banks show the free/Pro split.
    await _waitFor(tester, find.text('Ready for the YDS?'), 'home greeting');
    expect(tester.takeException(), isNull);
    await _shot(binding, tester, '02_home');

    await tester.scrollUntilVisible(
      find.textContaining('First 14 free').first,
      300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );
    await tester.pump(const Duration(milliseconds: 400));
    // 14 banks x 40 questions: first 14 of each bank free, 26 with Pro.
    expect(find.textContaining('First 14 free'), findsWidgets);
    expect(find.textContaining('26 with Pro'), findsWidgets);
    expect(find.byIcon(Icons.lock_outline_rounded), findsWidgets);
    await _shot(binding, tester, '03_home_banks_locked');

    // --- Practice: daily counter, free/Pro summary, rewarded entry.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Practice'),
      ),
    );
    await _waitFor(tester, find.text('Quick modes'), 'practice page');
    await tester.scrollUntilVisible(
      find.textContaining('free answers left'),
      300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );
    await tester.pump(const Duration(milliseconds: 400));
    // Whole-bank summary: 14 x 14 free, 14 x 26 paid; 25 answers and
    // 1 mock exam left today for a fresh free user.
    expect(find.text('Free 196 questions · 364 with Pro'), findsOneWidget);
    expect(
      find.text('Today: 25 free answers left · 1 free mock left'),
      findsOneWidget,
    );
    await _shot(binding, tester, '04_practice_summary');

    await tester.scrollUntilVisible(
      find.text('Watch an ad · open 10 questions').first,
      300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Watch an ad · open 10 questions'), findsWidgets);
    expect(find.textContaining('First 14 free'), findsWidgets);
    await _shot(binding, tester, '05_practice_bank_unlock');

    // --- Paywall: reached the way a user reaches it, from Settings.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await _waitFor(tester, find.text('Settings'), 'settings page');
    await tester.scrollUntilVisible(
      find.text('Upgrade to Pro'),
      300,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 30,
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Upgrade to Pro'));
    await _waitFor(
      tester,
      find.text('Unlock everything for your test'),
      'paywall headline',
    );
    expect(find.text('Continue'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _shot(binding, tester, '06_paywall');

    // --- Settings segmented control: theme labels must not break words
    // in any locale (Muhammad's learnarabic note). Screenshot each locale
    // and assert every segment label renders on a single line.
    Future<void> checkSegments(List<String> labels, String shot) async {
      for (final label in labels) {
        final finder = find.descendant(
          of: find.byType(SegmentedButton<String>),
          matching: find.text(label),
        );
        expect(finder, findsOneWidget, reason: 'segment label $label');
        final size = tester.getSize(finder);
        // One line of labelLarge text is ~20dp tall; a wrapped/broken
        // word would roughly double it.
        expect(
          size.height,
          lessThan(28),
          reason: 'segment label $label wrapped: $size',
        );
      }
      expect(tester.takeException(), isNull);
      // Bring the segmented control itself into the screenshot.
      await tester.ensureVisible(find.byType(SegmentedButton<String>));
      await tester.pump(const Duration(milliseconds: 400));
      await _shot(binding, tester, shot);
    }

    // Paywall was pushed from Settings, so back returns to Settings
    // (the bottom NavigationBar is not present on the paywall route).
    await tester.tap(find.byIcon(Icons.close));
    await _waitFor(tester, find.text('Theme'), 'settings theme (en)');
    await tester.pump(const Duration(milliseconds: 400));
    await checkSegments(['System', 'Light', 'Dark'], '07_settings_en');

    // Switch language to Turkish via the settings dropdown.
    await tester.ensureVisible(find.text('English').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    await _waitFor(tester, find.text('Türkçe'), 'language menu (tr)');
    await tester.tap(find.text('Türkçe').last);
    await tester.pumpAndSettle();
    await _waitFor(tester, find.text('Tema'), 'settings theme (tr)');
    await tester.pump(const Duration(milliseconds: 400));
    await checkSegments(['Sistem', 'Açık', 'Koyu'], '08_settings_tr');

    // Switch language to Arabic (RTL).
    await tester.ensureVisible(find.text('Türkçe').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Türkçe').last);
    await tester.pumpAndSettle();
    await _waitFor(tester, find.text('العربية'), 'language menu (ar)');
    await tester.tap(find.text('العربية').last);
    await tester.pumpAndSettle();
    await _waitFor(tester, find.text('المظهر'), 'settings theme (ar)');
    await tester.pump(const Duration(milliseconds: 400));
    await checkSegments(['النظام', 'فاتح', 'داكن'], '09_settings_ar');
  });
}

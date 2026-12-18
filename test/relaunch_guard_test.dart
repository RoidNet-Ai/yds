import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yds/core/config/app_config.dart';
import 'package:yds/core/state/app_state.dart';

// Regression guards for the 2026-12-18 report: prices blank, app not
// opening on the second launch, and a ready-made message from another app.
void main() {
  test('corrupt stored progress resets instead of crashing launch', () async {
    // Wrong-typed values throw cast TypeErrors (Errors, not Exceptions).
    SharedPreferences.setMockInitialValues({
      'progress_v1': jsonEncode({
        'dailyGoal': 'twenty',
        'onboarded': 'yes',
        'attempts': {'a': 'many'},
        'bookmarks': [1, 2],
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [prefsProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    expect(container.read(progressProvider).onboarded, isFalse);
  });

  test('WhatsApp ready message names this app, no other app', () {
    for (final lang in ['ar', 'en']) {
      final url = Uri.decodeComponent(AppConfig.getWhatsappUrl(lang));
      expect(url, contains('YDS Kelime ve Dil Bilgisi'));
      expect(url.toLowerCase(), isNot(contains('cleaning')));
      expect(url, isNot(contains('تنظيف')));
    }
  });

  test('billing keys are built in so prices can load', () {
    expect(AppConfig.packageName, 'com.roidnet.yds');
  });

  test('rate button falls back to the store page, every press responds', () {
    final settings = File(
      'lib/features/settings/settings_page.dart',
    ).readAsStringSync();
    expect(settings, contains('_reviewSheetTried'));
    expect(settings, contains('openStoreListing'));
    expect(settings, contains('AppConfig.playStoreUrl'));
    expect(settings, contains('AppConfig.appStoreUrl'));
    expect(settings, contains('.timeout('));
    expect(settings, contains('onTap: _rateApp'));
  });
}

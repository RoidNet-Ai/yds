// PAYWALL_SHOT=1 flutter test test/paywall_shot_test.dart -> build/pw/paywall.png
// Renders the paywall with the spec prices (mocked offering) for App Store
// review reference. Skipped in the default test run.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yds/core/billing/billing.dart';
import 'package:yds/core/state/app_state.dart';
import 'package:yds/core/theme/app_theme.dart';
import 'package:yds/features/paywall/paywall_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBilling extends BillingNotifier {
  _FakeBilling(this._s);
  final BillingState _s;
  @override
  BillingState build() => _s;
}

Package _pkg(String id, double price, String ps, String cur) => Package(
  id,
  PackageType.custom,
  StoreProduct(id, 'd', id, price, ps, cur),
  PresentedOfferingContext('default', null, null),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'paywall shot',
    skip: Platform.environment['PAYWALL_SHOT'] == null,
    (tester) async {
      final sdk = Platform.environment['FLUTTER_ROOT']!;
      Future<ByteData> bytes(String n) async =>
          File('$sdk/bin/cache/artifacts/material_fonts/$n')
              .readAsBytesSync()
              .buffer
              .asByteData();
      Future<ByteData> f(String p) async =>
          File(p).readAsBytesSync().buffer.asByteData();
      final main = FontLoader('Lato')
        ..addFont(f('assets/fonts/lato/Lato-Regular.ttf'))
        ..addFont(f('assets/fonts/lato/Lato-Bold.ttf'));
      await main.load();
      final alm = FontLoader('Almarai')
        ..addFont(f('assets/fonts/almarai/Almarai-Regular.ttf'))
        ..addFont(f('assets/fonts/almarai/Almarai-Bold.ttf'));
      await alm.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(bytes('MaterialIcons-Regular.otf'));
      await icons.load();

      tester.view.physicalSize = const Size(1170, 3600);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'locale': 'tr'});
      final prefs = await SharedPreferences.getInstance();

      final offering = Offering(
        'default',
        'default',
        const <String, Object>{},
        [
          _pkg('pro_weekly', 99.99, 'TRY 99.99', 'TRY'),
          _pkg('pro_monthly', 199.99, 'TRY 199.99', 'TRY'),
          _pkg('pro_yearly', 1499.99, 'TRY 1,499.99', 'TRY'),
          _pkg('pro_lifetime', 2999.99, 'TRY 2,999.99', 'TRY'),
        ],
      );
      final state = BillingState(configured: true, current: offering);

      final key = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(prefs),
            billingProvider.overrideWith(() => _FakeBilling(state)),
          ],
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.build(Brightness.light),
              home: const PaywallPage(
                args: PaywallArgs(source: PaywallSource.settings),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.runAsync(() async {
        final b =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 2);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('build/pw/paywall.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(data!.buffer.asUint8List());
      });
    },
  );
}

// Android back on the first-run onboarding: one step back, then
// "press back again to exit" (second press within 2 s exits).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yds/app.dart';
import 'package:yds/core/state/app_state.dart';
import 'package:yds/features/onboarding/onboarding_page.dart';
import 'package:yds/widgets/back_scope.dart';

double _progress(WidgetTester t) => t
    .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
    .value!;

void main() {
  testWidgets('onboarding: back goes one step, then asks, then exits', (
    t,
  ) async {
    var exits = 0;
    BackScope.exit = () => exits++;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: const CdlPrepApp(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsOneWidget);
    Future<void> next() async {
      await t.tap(find.byType(FilledButton).last);
      await t.pumpAndSettle();
    }

    Future<void> back() async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    await next();
    await next();
    expect(_progress(t), 0.75);
    await back();
    expect(_progress(t), 0.5);
    await back();
    expect(_progress(t), 0.25);
    expect(find.byType(SnackBar), findsNothing);
    expect(exits, 0);
    await back();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(exits, 0);
    await back();
    expect(exits, 1);
    await t.pump(const Duration(seconds: 3));
  });
}

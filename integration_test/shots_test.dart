import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yds/main.dart' as app;

Future<void> pumpFor(WidgetTester t, int ms) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final b = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('store shots', (t) async {
    const dirPath = String.fromEnvironment('SHOT_DIR', defaultValue: '/tmp/shots/x');
    Directory(dirPath).createSync(recursive: true);
    var n = 0;
    Future<void> shot() async {
      await b.convertFlutterSurfaceToImage();
      await t.pump();
      final bytes = await b.takeScreenshot('s$n');
      File('$dirPath/${(++n).toString().padLeft(2, '0')}.png').writeAsBytesSync(bytes);
    }

    await app.main();
    await pumpFor(t, 7000);
    await shot();
    Finder nav() => find.byType(NavigationBar);
    Finder bnav() => find.byType(BottomNavigationBar);
    for (var i = 0; i < 4 && nav().evaluate().isEmpty && bnav().evaluate().isEmpty; i++) {
      final btn = find.byWidgetPredicate((w) => w is FilledButton || w is ElevatedButton);
      if (btn.evaluate().isEmpty) break;
      await t.tap(btn.last, warnIfMissed: false);
      await pumpFor(t, 2500);
      await shot();
    }
    List<Finder> tabs = [];
    if (nav().evaluate().isNotEmpty) {
      final d = find.descendant(of: nav(), matching: find.byType(NavigationDestination));
      for (var i = 0; i < d.evaluate().length; i++) tabs.add(d.at(i));
    } else if (bnav().evaluate().isNotEmpty) {
      final d = find.descendant(of: bnav(), matching: find.byType(InkResponse));
      for (var i = 0; i < d.evaluate().length; i++) tabs.add(d.at(i));
    }
    for (final f in tabs) {
      if (n >= 7) break;
      await t.tap(f, warnIfMissed: false);
      await pumpFor(t, 2500);
      await shot();
    }
    final sc = find.byType(Scrollable);
    if (sc.evaluate().isNotEmpty && n < 8) {
      await t.drag(sc.first, const Offset(0, -500));
      await pumpFor(t, 1500);
      await shot();
    }
  });
}

// Arabic count strings must agree with the number: one, two, 3-10 and 11+
// each take a different form, so a hard-coded singular reads wrong from three
// upwards.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yds/core/l10n/strings.dart';

void main() {
  testWidgets('bank progress and practice tile agree with the count', (
    tester,
  ) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar'), Locale('en')],
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final few = Strings.of(ctx).t('homeOfBank', {'done': '5', 'total': '20'});
    expect(few.contains('5 أسئلة'), isTrue, reason: few);
    expect(few.contains('20 سؤالًا'), isTrue, reason: few);
    final one = Strings.of(ctx).t('homeOfBank', {'done': '1', 'total': '20'});
    expect(one.contains('سؤال واحد'), isTrue, reason: one);
    final tile = Strings.of(ctx)
        .t('practiceTileSub', {'n': '8', 'a': '2', 'm': '3'});
    expect(tile.contains('8 أسئلة'), isTrue, reason: tile);
    expect(tile.contains('3 أسئلة خطأ'), isTrue, reason: tile);
    final tileOne = Strings.of(ctx)
        .t('practiceTileSub', {'n': '1', 'a': '0', 'm': '1'});
    expect(tileOne.contains('سؤال واحد'), isTrue, reason: tileOne);
  });
}

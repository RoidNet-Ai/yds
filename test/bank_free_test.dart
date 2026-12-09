import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yds/core/config/free_tier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a free user opens the first 100 questions of a bank, not a share', () {
    expect(freeCountFor(339), 100);
    expect(freeCountFor(100), 100);
    expect(freeCountFor(101), 100);
    expect(freeCountFor(66), 66);
    expect(freeCountFor(0), 0);
  });

  test('a rewarded video grants 10 unlocks capped at the paid questions',
      () async {
    SharedPreferences.setMockInitialValues({});
    expect(await BankUnlocks.of('c'), 0);
    expect(await BankUnlocks.grant('c', 10, 39), 10);
    expect(await BankUnlocks.of('c'), 10);
    expect(await BankUnlocks.grant('c', 10, 39), 10);
    expect(await BankUnlocks.of('c'), 20);
    expect(await BankUnlocks.grant('c', 10, 39), 10);
    expect(await BankUnlocks.grant('c', 10, 39), 9);
    expect(await BankUnlocks.of('c'), 39);
    expect(await BankUnlocks.of('other'), 0);
  });
}

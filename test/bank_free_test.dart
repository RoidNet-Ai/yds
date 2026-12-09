import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yds/core/config/free_tier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a free user opens 35% of a bank, rounded, capped at 100', () {
    expect(freeCountFor(339), 100);
    expect(freeCountFor(100), 35);
    expect(freeCountFor(101), 35);
    expect(freeCountFor(66), 23);
    expect(freeCountFor(20), 7);
    expect(freeCountFor(14), 5);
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

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yds/core/config/free_tier.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the free tier is 35 percent of the bank, rounded, capped at 100', () {
    expect(freeCountFor(0), 0);
    expect(freeCountFor(10), 4);
    expect(freeCountFor(40), 14);
    expect(freeCountFor(400), 100);
    expect(freeCountFor(2000), 100);
  });

  test('a rewarded video grants ten questions but never the last paid one', () async {
    // 40 questions, 14 free, 26 paid: one video grants 10, and the last paid
    // question stays locked no matter how many videos are watched.
    final first = await BankUnlocks.grant('bank', 10, 26);
    expect(first, 10);
    await BankUnlocks.grant('bank', 10, 26);
    final third = await BankUnlocks.grant('bank', 10, 26);
    expect(third, 5, reason: '26 paid questions minus one always locked is 25');
    final fourth = await BankUnlocks.grant('bank', 10, 26);
    expect(fourth, 0, reason: 'three videos a day is the cap');
    expect(await BankUnlocks.of('bank'), 25);
  });

  test('a bank with one paid question gives nothing', () async {
    expect(await BankUnlocks.grant('tiny', 10, 1), 0);
  });

  test('the day rolls over', () async {
    await BankUnlocks.grant('bank', 10, 26);
    SharedPreferences.setMockInitialValues({
      'unlock_day': '2000-1-1',
      'unlock_bank': 10,
      'grants_bank': 3,
    });
    expect(await BankUnlocks.of('bank'), 0);
    expect(await BankUnlocks.grant('bank', 10, 26), 10);
  });

  test('the screen knows when an ad would buy nothing', () async {
    expect(await BankUnlocks.grantsLeft('b'), 3);
    await BankUnlocks.grant('b', 10, 26);
    expect(await BankUnlocks.grantsLeft('b'), 2);
    expect(BankUnlocks.roomFor(26, 25), 0, reason: 'only the last paid one is left');
    expect(BankUnlocks.roomFor(26, 20), 5);
    expect(BankUnlocks.roomFor(1, 0), 0, reason: 'one paid question is never opened');
    expect(BankUnlocks.roomFor(0, 0), 0);
  });
}

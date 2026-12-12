import 'package:shared_preferences/shared_preferences.dart';

/// Free tier for the question banks: 35% of each bank, capped at
/// [kFreeQuestionsPerBank], the share the owner set for every app. The rest of a bank needs Pro, and a completed
/// rewarded video opens 10 more questions in one bank for the rest of the day.
///
/// This sits next to [AppConfig.freePracticePerDay] (25 answers a day) and
/// [AppConfig.freeMocksPerDay] (one timed mock a day); all three apply at once.
const int kFreeQuestionsPerBank = 100;

/// Questions a free user may open in a bank of [n] questions: 35% of the
/// bank, rounded to the nearest question and capped at [kFreeQuestionsPerBank].
/// Integer arithmetic on purpose: (n * 0.35).round() turns 10 into 3, because
/// 0.35 is stored as 0.34999... and 3.5 then rounds down.
int freeCountFor(int n) {
  if (n <= 0) return 0;
  final c = (n * 35 + 50) ~/ 100;
  return c < kFreeQuestionsPerBank ? c : kFreeQuestionsPerBank;
}

/// The most questions a bank's rewarded videos may open in one day: 40% of
/// the bank's paid questions, and never the whole bank. Videos stop paying out
/// at whichever limit is lower.
int rewardedLimitFor(int cap) {
  if (cap <= 1) return 0;
  final pct = cap * 40 ~/ 100;
  final allButOne = cap - 1;
  return pct < allButOne ? pct : allButOne;
}

/// Per-bank unlocks earned by watching a rewarded video, valid for one day.
class BankUnlocks {
  BankUnlocks._();

  static const _dayKey = 'unlock_day';

  static String _key(String bankId) => 'unlock_$bankId';

  static String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  /// Unlocks still valid today for [bankId].
  static Future<int> of(String bankId) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_dayKey) != _today()) return 0;
    return prefs.getInt(_key(bankId)) ?? 0;
  }

  /// Grants up to [n] unlocks for today, capped at [cap] (the bank's paid
  /// questions); returns the number actually granted.
  /// Videos one bank may reward in one day. The page promises +10 questions
  /// per video per bank per day; without a ceiling a user could watch their way
  /// through a whole small bank and never need Pro.
  static const int kAdGrantsPerBankPerDay = 3;

  static String _videoKey(String bankId) => 'grants_$bankId';
  /// Videos still available today for [bankId]. The screen asks this before it
  /// offers an ad, so no ad ever plays for zero questions.
  static Future<int> grantsLeft(String bankId) async {
    final prefs = await SharedPreferences.getInstance();
    final videos = prefs.getString(_dayKey) == _today()
        ? (prefs.getInt(_videoKey(bankId)) ?? 0)
        : 0;
    final left = kAdGrantsPerBankPerDay - videos;
    return left > 0 ? left : 0;
  }

  /// Paid questions a video can still open in a bank with [cap] paid questions
  /// of which [unlocked] are already open today. Zero means an ad buys nothing.
  static int roomFor(int cap, int unlocked) {
    final limit = rewardedLimitFor(cap);
    final room = limit - unlocked;
    return room > 0 ? room : 0;
  }

  /// Grants up to [n] unlocks for today. [cap] is the number of paid questions
  /// in the bank; one of them always stays locked, so the bank is never fully
  /// open without Pro, and at most [kAdGrantsPerBankPerDay] videos count in one
  /// bank in one day.
  static Future<int> grant(String bankId, int n, int cap) async {
    final prefs = await SharedPreferences.getInstance();
    final fresh = prefs.getString(_dayKey) == _today();
    final cur = fresh ? (prefs.getInt(_key(bankId)) ?? 0) : 0;
    final videos = fresh ? (prefs.getInt(_videoKey(bankId)) ?? 0) : 0;
    if (videos >= kAdGrantsPerBankPerDay) return 0;
    final limit = rewardedLimitFor(cap);
    final room = limit - cur;
    final add = room <= 0 ? 0 : n.clamp(0, room);
    if (add > 0) {
      await prefs.setString(_dayKey, _today());
      await prefs.setInt(_key(bankId), cur + add);
      await prefs.setInt(_videoKey(bankId), videos + 1);
    }
    return add;
  }
}

/// The questions of [bank] a user may open from [pool]: everything for Pro,
/// otherwise the free part of the bank (first [freeCountFor] questions, plus
/// today's rewarded unlocks). Every entry point that starts a practice quiz
/// from a bank goes through here, so no screen can open the whole bank by
/// forgetting the gate.
Future<List<T>> gatedPool<T>(
  List<T> bank,
  List<T> pool, {
  required bool gating,
  required String bankId,
  required String Function(T) idOf,
}) async {
  if (!gating) return pool;
  final unlocked = await BankUnlocks.of(bankId);
  final openIds =
      bank.take(freeCountFor(bank.length) + unlocked).map(idOf).toSet();
  return pool.where((q) => openIds.contains(idOf(q))).toList();
}

/// Groups a flat question list back into its banks, preserving bank order.
/// [all] must be in bank order (the repository loads bank by bank).
Map<String, List<T>> banksOf<T>(List<T> all, String Function(T) categoryOf) {
  final banks = <String, List<T>>{};
  for (final q in all) {
    banks.putIfAbsent(categoryOf(q), () => []).add(q);
  }
  return banks;
}

/// [pool] filtered to the open part of every bank: the free part of each
/// bank plus today's rewarded unlocks. Mixed pools (exams, smart modes,
/// review, search, question of the day) go through here so no mixed entry
/// point can draw paid questions for a free user.
Future<List<T>> gatedAll<T>(
  List<T> pool,
  List<T> all, {
  required bool gating,
  required String Function(T) idOf,
  required String Function(T) categoryOf,
}) async {
  if (!gating) return pool;
  final openIds = <String>{};
  for (final entry in banksOf(all, categoryOf).entries) {
    final unlocked = await BankUnlocks.of(entry.key);
    openIds.addAll(
      entry.value
          .take(freeCountFor(entry.value.length) + unlocked)
          .map(idOf),
    );
  }
  return pool.where((q) => openIds.contains(idOf(q))).toList();
}

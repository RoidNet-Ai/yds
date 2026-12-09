import 'package:shared_preferences/shared_preferences.dart';

/// Free tier for the question banks: a fixed number of questions per bank, the
/// same shape dgsprep uses. The rest of a bank needs Pro, and a completed
/// rewarded video opens 10 more questions in one bank for the rest of the day.
///
/// This sits next to [AppConfig.freePracticePerDay] (25 answers a day) and
/// [AppConfig.freeMocksPerDay] (one timed mock a day); all three apply at once.
const int kFreeQuestionsPerBank = 100;

/// Questions a free user may open in a bank of [n] questions.
int freeCountFor(int n) => n < kFreeQuestionsPerBank ? n : kFreeQuestionsPerBank;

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
  static Future<int> grant(String bankId, int n, int cap) async {
    final prefs = await SharedPreferences.getInstance();
    final cur = prefs.getString(_dayKey) == _today()
        ? (prefs.getInt(_key(bankId)) ?? 0)
        : 0;
    final add = n.clamp(0, cap - cur);
    if (add > 0) {
      await prefs.setString(_dayKey, _today());
      await prefs.setInt(_key(bankId), cur + add);
    }
    return add;
  }
}

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

final prefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('override in main'),
);

/// One finished exam record.
class ExamResult {
  const ExamResult({
    required this.categoryId,
    required this.correct,
    required this.total,
    required this.passed,
    required this.secondsUsed,
    required this.dateIso,
  });

  final String categoryId;
  final int correct;
  final int total;
  final bool passed;
  final int secondsUsed;
  final String dateIso;

  Map<String, dynamic> toJson() => {
    'categoryId': categoryId,
    'correct': correct,
    'total': total,
    'passed': passed,
    'secondsUsed': secondsUsed,
    'dateIso': dateIso,
  };

  factory ExamResult.fromJson(Map<String, dynamic> j) => ExamResult(
    categoryId: j['categoryId'] as String,
    correct: j['correct'] as int,
    total: j['total'] as int,
    passed: j['passed'] as bool,
    secondsUsed: j['secondsUsed'] as int,
    dateIso: j['dateIso'] as String,
  );
}

class ProgressData {
  const ProgressData({
    this.attempts = const {},
    this.correct = const {},
    this.missedStreak = const {},
    this.bookmarks = const {},
    this.exams = const [],
    this.daily = const {},
    this.practiceDaily = const {},
    this.themeCode = 'system',
    this.dailyGoal = AppConfig.defaultDailyGoal,
    this.onboarded = false,
    this.targetClass = 'A',
    this.endorsements = const {},
    this.disclaimerAccepted = false,
    this.lastCategory = '',
    this.localeCode = 'system',
    this.testWindow = '',
    this.firstPaywallShown = false,
    this.resultPaywallShown = false,
    this.welcomeShown = false,
  });

  /// questionId -> attempts
  final Map<String, int> attempts;

  /// questionId -> correct answers
  final Map<String, int> correct;

  /// questionId -> consecutive correct since last miss (queue exits at 2)
  final Map<String, int> missedStreak;

  final Set<String> bookmarks;
  final List<ExamResult> exams;

  /// 'yyyy-MM-dd' -> answered count
  final Map<String, int> daily;

  /// Per-day count of checked practice answers (excludes mock exams).
  final Map<String, int> practiceDaily;

  final String themeCode;
  final int dailyGoal;
  final bool onboarded;
  final String targetClass;
  final Set<String> endorsements;
  final bool disclaimerAccepted;
  final String lastCategory;

  /// 'system', 'tr' or 'en'.
  final String localeCode;

  /// Planned test date window: '' (not asked), 'soon' (within 2 weeks),
  /// 'month' (within a month), 'later', 'none'.
  final String testWindow;
  final bool firstPaywallShown;
  final bool resultPaywallShown;
  final bool welcomeShown;

  Set<String> get missed => missedStreak.keys.toSet();

  int get answeredCount => attempts.length;

  int get totalCorrect {
    var n = 0;
    for (final v in correct.values) {
      n += v;
    }
    return n;
  }

  int get totalAttempts {
    var n = 0;
    for (final v in attempts.values) {
      n += v;
    }
    return n;
  }

  double get accuracy => totalAttempts == 0 ? 0 : totalCorrect / totalAttempts;

  static String _today() {
    final d = DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Finished mock exams today (local date).
  int get examsToday {
    final t = _today();
    return exams.where((e) => e.dateIso.startsWith(t)).length;
  }

  int get todayCount => daily[_today()] ?? 0;

  int get practiceTodayCount => practiceDaily[_today()] ?? 0;

  int get streak {
    var n = 0;
    var day = DateTime.now();
    if ((daily[_today()] ?? 0) == 0) {
      day = day.subtract(const Duration(days: 1));
    }
    while (true) {
      final key =
          '${day.year.toString().padLeft(4, '0')}-'
          '${day.month.toString().padLeft(2, '0')}-'
          '${day.day.toString().padLeft(2, '0')}';
      if ((daily[key] ?? 0) > 0) {
        n++;
        day = day.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }
    return n;
  }

  ProgressData copyWith({
    Map<String, int>? attempts,
    Map<String, int>? correct,
    Map<String, int>? missedStreak,
    Set<String>? bookmarks,
    List<ExamResult>? exams,
    Map<String, int>? daily,
    Map<String, int>? practiceDaily,
    String? themeCode,
    int? dailyGoal,
    bool? onboarded,
    String? targetClass,
    Set<String>? endorsements,
    bool? disclaimerAccepted,
    String? lastCategory,
    String? localeCode,
    String? testWindow,
    bool? firstPaywallShown,
    bool? resultPaywallShown,
    bool? welcomeShown,
  }) {
    return ProgressData(
      attempts: attempts ?? this.attempts,
      correct: correct ?? this.correct,
      missedStreak: missedStreak ?? this.missedStreak,
      bookmarks: bookmarks ?? this.bookmarks,
      exams: exams ?? this.exams,
      daily: daily ?? this.daily,
      practiceDaily: practiceDaily ?? this.practiceDaily,
      themeCode: themeCode ?? this.themeCode,
      dailyGoal: dailyGoal ?? this.dailyGoal,
      onboarded: onboarded ?? this.onboarded,
      targetClass: targetClass ?? this.targetClass,
      endorsements: endorsements ?? this.endorsements,
      disclaimerAccepted: disclaimerAccepted ?? this.disclaimerAccepted,
      lastCategory: lastCategory ?? this.lastCategory,
      localeCode: localeCode ?? this.localeCode,
      testWindow: testWindow ?? this.testWindow,
      firstPaywallShown: firstPaywallShown ?? this.firstPaywallShown,
      resultPaywallShown: resultPaywallShown ?? this.resultPaywallShown,
      welcomeShown: welcomeShown ?? this.welcomeShown,
    );
  }

  /// Values the settings controls can show. A stored value outside these lists
  /// (an older build, a restored backup, a hand-edited fixture) would leave a
  /// dropdown with no selected label, so it is clamped on load, not in the widget.
  static const themeCodes = {'system', 'light', 'dark'};
  static const localeCodes = {'system', 'tr', 'en', 'ar'};

  /// Whether the stored class is one this build offers.
  bool get hasKnownTargetClass => AppConfig.classCodes.contains(targetClass);

  /// The class the UI may show. A stored code this build does not offer is
  /// kept exactly as stored and drawn as the default class, because rewriting
  /// it would take a person's setting away without telling them: the store is
  /// the record of what they chose, and a build that no longer knows the code
  /// is the thing that is wrong. [ProgressNotifier.build] says so out loud in
  /// debug instead of looking healthy.
  String get targetClassForDisplay =>
      hasKnownTargetClass ? targetClass : AppConfig.classCodes.first;

  ProgressData sanitized() => copyWith(
    themeCode: themeCodes.contains(themeCode) ? themeCode : 'system',
    localeCode: localeCodes.contains(localeCode) ? localeCode : 'system',
    dailyGoal: AppConfig.dailyGoalOptions.contains(dailyGoal)
        ? dailyGoal
        : AppConfig.defaultDailyGoal,
  );
}

class ProgressNotifier extends Notifier<ProgressData> {
  static const _key = 'progress_v1';

  @override
  ProgressData build() {
    final prefs = ref.watch(prefsProvider);
    final raw = prefs.getString(_key);
    if (raw == null) return const ProgressData();
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      Map<String, int> mapOf(String k) =>
          ((j[k] as Map<String, dynamic>?) ?? {}).map(
            (key, value) => MapEntry(key, (value as num).toInt()),
          );
      final data = ProgressData(
        attempts: mapOf('attempts'),
        correct: mapOf('correct'),
        missedStreak: mapOf('missedStreak'),
        bookmarks: ((j['bookmarks'] as List<dynamic>?) ?? [])
            .cast<String>()
            .toSet(),
        exams: ((j['exams'] as List<dynamic>?) ?? [])
            .map((e) => ExamResult.fromJson(e as Map<String, dynamic>))
            .toList(),
        daily: mapOf('daily'),
        practiceDaily: mapOf('practiceDaily'),
        themeCode: j['themeCode'] as String? ?? 'system',
        dailyGoal: j['dailyGoal'] as int? ?? AppConfig.defaultDailyGoal,
        onboarded: j['onboarded'] as bool? ?? false,
        targetClass: j['targetClass'] as String? ?? 'A',
        endorsements: ((j['endorsements'] as List<dynamic>?) ?? [])
            .cast<String>()
            .toSet(),
        disclaimerAccepted: j['disclaimerAccepted'] as bool? ?? false,
        lastCategory: j['lastCategory'] as String? ?? '',
        localeCode: j['localeCode'] as String? ?? 'system',
        testWindow: j['testWindow'] as String? ?? '',
        firstPaywallShown: j['firstPaywallShown'] as bool? ?? false,
        resultPaywallShown: j['resultPaywallShown'] as bool? ?? false,
        welcomeShown: j['welcomeShown'] as bool? ?? false,
      );
      // An unrecognised class code is not repaired: it stays in the store and
      // the UI reads targetClassForDisplay. It is still an error - a value the
      // app cannot act on means a setting the person set and cannot see - so a
      // debug build says which value and which codes, rather than loading
      // quietly with the setting already overwritten.
      assert(
        data.hasKnownTargetClass,
        'stored targetClass "${data.targetClass}" is not one of '
        '${AppConfig.classCodes}: kept as stored, shown as '
        '"${data.targetClassForDisplay}"',
      );
      final clean = data.sanitized();
      if (clean.themeCode != data.themeCode ||
          clean.localeCode != data.localeCode ||
          clean.dailyGoal != data.dailyGoal) {
        // Write the defaults back once the notifier has its state.
        Future.microtask(_save);
      }
      return clean;
    } on AssertionError {
      // The loud half of the check above: a debug build must not swallow it in
      // the catch below, which exists for corrupt progress, not for a value the
      // app can read but cannot act on.
      rethrow;
    } catch (_) {
      // Exception AND TypeError: a stored value of the wrong type (older
      // build, restored backup) throws a cast TypeError, which is an Error,
      // not an Exception. Corrupt progress must reset, never crash launch.
      return const ProgressData();
    }
  }

  Future<void> _save() async {
    final prefs = ref.read(prefsProvider);
    final s = state;
    await prefs.setString(
      ProgressNotifier._key,
      jsonEncode({
        'attempts': s.attempts,
        'correct': s.correct,
        'missedStreak': s.missedStreak,
        'bookmarks': s.bookmarks.toList(),
        'exams': s.exams.map((e) => e.toJson()).toList(),
        'daily': s.daily,
        'practiceDaily': s.practiceDaily,
        'themeCode': s.themeCode,
        'dailyGoal': s.dailyGoal,
        'onboarded': s.onboarded,
        'targetClass': s.targetClass,
        'endorsements': s.endorsements.toList(),
        'disclaimerAccepted': s.disclaimerAccepted,
        'lastCategory': s.lastCategory,
        'localeCode': s.localeCode,
        'testWindow': s.testWindow,
        'firstPaywallShown': s.firstPaywallShown,
        'resultPaywallShown': s.resultPaywallShown,
        'welcomeShown': s.welcomeShown,
      }),
    );
  }

  /// Record one answered question. Returns nothing; updates stats,
  /// missed queue and daily activity.
  /// True while the store screenshots are being rendered.
  ///
  /// A capture drives the app to reach the screens it photographs, and a tap on
  /// a quiz records an answer - which made the accuracy in a frame a fact about
  /// the harness rather than about the seed. `!kReleaseMode` is part of the
  /// constant: a flag a release build can reach is one this app refuses.
  static const bool captureMode =
      bool.fromEnvironment('CAPTURE_MODE') && !kReleaseMode;

  Future<void> recordAnswer(
    String questionId,
    bool isCorrect, {
    bool practice = true,
  }) async {
    if (captureMode) return;
    final s = state;
    final attempts = Map<String, int>.from(s.attempts)
      ..[questionId] = (s.attempts[questionId] ?? 0) + 1;
    final correct = Map<String, int>.from(s.correct);
    final missed = Map<String, int>.from(s.missedStreak);
    if (isCorrect) {
      correct[questionId] = (s.correct[questionId] ?? 0) + 1;
      if (missed.containsKey(questionId)) {
        final n = missed[questionId]! + 1;
        if (n >= 2) {
          missed.remove(questionId);
        } else {
          missed[questionId] = n;
        }
      }
    } else {
      missed[questionId] = 0;
    }
    final today = ProgressData._today();
    final daily = Map<String, int>.from(s.daily)
      ..[today] = (s.daily[today] ?? 0) + 1;
    final practiceDaily = Map<String, int>.from(s.practiceDaily);
    if (practice) {
      practiceDaily[today] = (practiceDaily[today] ?? 0) + 1;
    }
    state = s.copyWith(
      attempts: attempts,
      correct: correct,
      missedStreak: missed,
      daily: daily,
      practiceDaily: practiceDaily,
    );
    await _save();
  }

  Future<void> toggleBookmark(String questionId) async {
    final b = Set<String>.from(state.bookmarks);
    if (!b.remove(questionId)) b.add(questionId);
    state = state.copyWith(bookmarks: b);
    await _save();
  }

  Future<void> recordExam(ExamResult result) async {
    state = state.copyWith(exams: [...state.exams, result]);
    await _save();
  }

  Future<void> setTheme(String code) async {
    state = state.copyWith(themeCode: code);
    await _save();
  }

  Future<void> setLocale(String code) async {
    state = state.copyWith(localeCode: code);
    await _save();
  }

  Future<void> setTestWindow(String w) async {
    state = state.copyWith(testWindow: w);
    await _save();
  }

  Future<void> markPaywall({bool? first, bool? result, bool? welcome}) async {
    state = state.copyWith(
      firstPaywallShown: first,
      resultPaywallShown: result,
      welcomeShown: welcome,
    );
    await _save();
  }

  Future<void> setDailyGoal(int goal) async {
    state = state.copyWith(dailyGoal: goal);
    await _save();
  }

  Future<void> completeOnboarding(
    String targetClass,
    Set<String> endors,
  ) async {
    state = state.copyWith(
      onboarded: true,
      targetClass: targetClass,
      endorsements: endors,
    );
    await _save();
  }

  Future<void> acceptDisclaimer() async {
    state = state.copyWith(disclaimerAccepted: true);
    await _save();
  }

  Future<void> setLastCategory(String id) async {
    state = state.copyWith(lastCategory: id);
    await _save();
  }

  Future<void> resetAll() async {
    state = const ProgressData();
    await _save();
  }
}

final progressProvider = NotifierProvider<ProgressNotifier, ProgressData>(
  ProgressNotifier.new,
);

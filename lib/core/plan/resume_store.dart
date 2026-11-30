import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Snapshot of a timed exam in progress, saved after every answer so an
/// app crash or kill never loses it. Answers are stored as the chosen
/// choice TEXT because choices are shuffled each time the bank loads.
class ExamSnapshot {
  const ExamSnapshot({
    required this.title,
    required this.categoryId,
    required this.questionIds,
    required this.index,
    required this.answers,
    required this.deadlineMs,
    required this.limitSec,
    required this.startedMs,
  });

  final String title;
  final String categoryId;
  final List<String> questionIds;
  final int index;

  /// question id -> chosen choice text
  final Map<String, String> answers;

  /// Wall-clock deadline (epoch ms). The clock keeps running while the
  /// app is closed, like a real timed exam.
  final int deadlineMs;
  final int limitSec;
  final int startedMs;

  int secondsLeft([int? nowMs]) {
    final n = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return ((deadlineMs - n) / 1000).ceil();
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'categoryId': categoryId,
        'ids': questionIds,
        'index': index,
        'answers': answers,
        'deadlineMs': deadlineMs,
        'limitSec': limitSec,
        'startedMs': startedMs,
      };

  static ExamSnapshot? fromJson(Map<String, dynamic> j) {
    try {
      return ExamSnapshot(
        title: j['title'] as String,
        categoryId: j['categoryId'] as String,
        questionIds: (j['ids'] as List<dynamic>).cast<String>(),
        index: j['index'] as int,
        answers: (j['answers'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, v as String)),
        deadlineMs: j['deadlineMs'] as int,
        limitSec: j['limitSec'] as int,
        startedMs: j['startedMs'] as int,
      );
    } catch (_) {
      return null;
    }
  }
}

class ResumeStore {
  ResumeStore(this._prefs);
  final SharedPreferences _prefs;
  static const _key = 'exam_resume_v1';

  ExamSnapshot? load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return null;
    try {
      return ExamSnapshot.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(ExamSnapshot s) =>
      _prefs.setString(_key, jsonEncode(s.toJson()));

  Future<void> clear() => _prefs.remove(_key);
}

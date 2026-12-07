import '../models/question.dart';
import '../state/app_state.dart';

/// Per-topic stats built from the progress record.
class TopicStat {
  const TopicStat({
    required this.categoryId,
    required this.weight,
    required this.bankSize,
    required this.answered,
    required this.attempts,
    required this.correct,
  });

  final String categoryId;
  final double weight;

  /// Questions in this topic.
  final int bankSize;

  /// Distinct questions tried at least once.
  final int answered;
  final int attempts;
  final int correct;

  double get accuracy => attempts == 0 ? 0 : correct / attempts;
  double get coverage => bankSize == 0 ? 0 : answered / bankSize;

  /// Topic score 0..1: accuracy, scaled down until at least half of the
  /// topic's questions have been tried.
  double get score {
    final cover = (coverage / 0.5).clamp(0.0, 1.0);
    return accuracy * cover;
  }
}

class Readiness {
  const Readiness({required this.topics, required this.percent});
  final List<TopicStat> topics;

  /// 0..100 study-progress estimate. It is not a prediction of any
  /// real exam result.
  final int percent;

  /// Topics sorted weakest first, only those with room to improve.
  List<TopicStat> get weakest {
    final list = topics.where((t) => t.bankSize > 0).toList()
      ..sort((a, b) => a.score.compareTo(b.score));
    return list;
  }
}

/// Builds the readiness estimate from practice history, weighted by the
/// topic weights in the manifest, blended with the last three mock exams.
Readiness computeReadiness({
  required ProgressData progress,
  required List<QuizCategory> categories,
  required Map<String, List<Question>> bank,
}) {
  final topics = <TopicStat>[];
  var weightSum = 0.0;
  var weighted = 0.0;
  for (final c in categories) {
    final qs = bank[c.id] ?? const <Question>[];
    var answered = 0, attempts = 0, correct = 0;
    for (final q in qs) {
      final a = progress.attempts[q.id] ?? 0;
      if (a > 0) answered++;
      attempts += a;
      correct += progress.correct[q.id] ?? 0;
    }
    final t = TopicStat(
      categoryId: c.id,
      weight: c.weight,
      bankSize: qs.length,
      answered: answered,
      attempts: attempts,
      correct: correct,
    );
    topics.add(t);
    if (qs.isNotEmpty) {
      weightSum += c.weight;
      weighted += c.weight * t.score;
    }
  }
  final practice = weightSum == 0 ? 0.0 : weighted / weightSum;
  var value = practice;
  if (progress.exams.isNotEmpty) {
    final last = progress.exams.reversed.take(3).toList();
    final avg =
        last
            .map((e) => e.total == 0 ? 0.0 : e.correct / e.total)
            .reduce((a, b) => a + b) /
        last.length;
    value = 0.7 * practice + 0.3 * avg;
  }
  return Readiness(
    topics: topics,
    percent: (value * 100).round().clamp(0, 100),
  );
}

/// Suggested questions per day to get through the not-yet-mastered part of
/// the bank before the exam date. Clamped to a sensible range.
int suggestedDailyGoal({
  required int bankSize,
  required int mastered,
  required int? daysLeft,
}) {
  final remaining = (bankSize - mastered).clamp(0, bankSize);
  if (daysLeft == null || daysLeft <= 0) return 20;
  // Two passes over what is left: first learn, then review.
  final perDay = (remaining * 2 / daysLeft).ceil();
  return perDay.clamp(5, 60);
}

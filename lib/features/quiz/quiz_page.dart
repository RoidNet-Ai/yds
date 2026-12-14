import '../../core/ads/fullscreen_ads.dart';
import '../../core/ads/native_ad_card.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/plan/plan_state.dart';
import '../../core/plan/resume_store.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/billing/billing.dart';
import '../../core/l10n/explanation_text.dart';
import '../../core/tts/read_aloud.dart';
import '../paywall/paywall_page.dart';
import 'session.dart';
import '../../core/l10n/text_direction.dart';

class QuizPage extends ConsumerStatefulWidget {
  const QuizPage({super.key, required this.config});
  final QuizConfig config;

  @override
  ConsumerState<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends ConsumerState<QuizPage> {
  int _index = 0;
  final Map<int, int> _answers = {};
  int? _picked;
  bool _checked = false;
  late final Stopwatch _watch;
  Timer? _timer;
  int? _secondsLeft;

  int _dailyBonus = 0;

  static const _bonusDayKey = 'yds_practice_bonus_day';
  static const _bonusKey = 'yds_practice_bonus';
  static const _bonusVideosKey = 'yds_practice_bonus_videos';

  /// Rewarded videos one day may pay out. Without a ceiling the +10 could be
  /// repeated all day and the daily limit would never bind.
  static const int kAdBonusVideosPerDay = 3;

  String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  Future<int> _bonus() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_bonusDayKey) != _today()) return 0;
    return prefs.getInt(_bonusKey) ?? 0;
  }

  Future<int> _videosLeft() async {
    final prefs = await SharedPreferences.getInstance();
    final used = prefs.getString(_bonusDayKey) == _today()
        ? (prefs.getInt(_bonusVideosKey) ?? 0)
        : 0;
    final left = kAdBonusVideosPerDay - used;
    return left > 0 ? left : 0;
  }

  Future<void> _grantBonus() async {
    final prefs = await SharedPreferences.getInstance();
    final b = prefs.getString(_bonusDayKey) == _today()
        ? (prefs.getInt(_bonusKey) ?? 0)
        : 0;
    final v = prefs.getString(_bonusDayKey) == _today()
        ? (prefs.getInt(_bonusVideosKey) ?? 0)
        : 0;
    await prefs.setString(_bonusDayKey, _today());
    await prefs.setInt(_bonusKey, b + 10);
    await prefs.setInt(_bonusVideosKey, v + 1);
  }

  Future<void> _offerLimitChoices() async {
    final canAd = await _videosLeft() > 0;
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('limitTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ctx.tr('limitBody')),
            // The ad button used to vanish here, which reads as a broken
            // screen. Say the day's answers are used up instead.
            if (!canAd)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(ctx.tr('dailyBonusUsed')),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('later'),
            child: Text(ctx.tr('notNow')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('pro'),
            child: Text(ctx.tr('seePro')),
          ),
          if (canAd)
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('ad'),
              child: Text(ctx.tr('watchAdBonus')),
            ),
        ],
      ),
    );
    if (!mounted || choice == null || choice == 'later') return;
    if (choice == 'pro') {
      context.push(
        '/paywall',
        extra: const PaywallArgs(source: PaywallSource.practiceLimit),
      );
      return;
    }
    // Strictly opt-in rewarded ad: +10 answers granted only on the SDK
    // reward callback.
    final shown = await FullScreenAds.showRewarded(onEarned: _grantBonus);
    if (!mounted) return;
    if (!shown) {
      context.push(
        '/paywall',
        extra: const PaywallArgs(source: PaywallSource.practiceLimit),
      );
      return;
    }
    final b = await _bonus();
    if (mounted) setState(() => _dailyBonus = b);
  }

  @override
  void initState() {
    super.initState();
    FullScreenAds.preloadInterstitial();
    _bonus().then((b) {
      if (mounted) setState(() => _dailyBonus = b);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _limitHit()) {
        context.pushReplacement(
          '/paywall',
          extra: const PaywallArgs(source: PaywallSource.limit),
        );
      }
    });
    _watch = Stopwatch()..start();
    final limit = widget.config.timeLimitSec;
    if (limit != null) {
      final snap = widget.config.resume;
      _startedMs = snap?.startedMs ?? DateTime.now().millisecondsSinceEpoch;
      _deadlineMs = snap?.deadlineMs ?? (_startedMs + limit * 1000);
      if (snap != null) {
        _index = snap.index.clamp(0, widget.config.questions.length - 1);
        for (var i = 0; i < widget.config.questions.length; i++) {
          final chosen = snap.answers[widget.config.questions[i].id];
          if (chosen == null) continue;
          final at = widget.config.questions[i].choices.indexOf(chosen);
          if (at >= 0) _answers[i] = at;
        }
        _picked = _answers[_index];
      }
      _secondsLeft = _remaining();
      if (widget.config.mode == QuizMode.exam) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _saveSnapshot());
      }
      if ((_secondsLeft ?? 1) <= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
      }
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _secondsLeft = _remaining());
        if ((_secondsLeft ?? 1) <= 0) _finish();
      });
    }
  }

  int _startedMs = 0;
  int _deadlineMs = 0;

  int _remaining() =>
      ((_deadlineMs - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();

  /// Saves the timed exam after every answer and page turn.
  Future<void> _saveSnapshot() async {
    if (config.mode != QuizMode.exam || config.timeLimitSec == null) return;
    await ref
        .read(resumeStoreProvider)
        .save(
          ExamSnapshot(
            title: config.title,
            categoryId: config.categoryId,
            questionIds: [for (final q in config.questions) q.id],
            index: _index,
            answers: {
              for (final e in _answers.entries)
                config.questions[e.key].id:
                    config.questions[e.key].choices[e.value],
            },
            deadlineMs: _deadlineMs,
            limitSec: config.timeLimitSec!,
            startedMs: _startedMs,
          ),
        );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  QuizConfig get config => widget.config;

  void _pick(int i) {
    if (config.mode == QuizMode.practice && _checked) return;
    setState(() {
      _picked = i;
      if (config.mode == QuizMode.exam) _answers[_index] = i;
    });
    _saveSnapshot();
  }

  Future<void> _check() async {
    if (_picked == null) return;
    // Free tier: a capped number of checked practice answers per day.
    if (config.mode == QuizMode.practice &&
        ref.read(billingProvider).gating &&
        ref.read(progressProvider).practiceTodayCount >=
            AppConfig.freePracticePerDay + _dailyBonus) {
      _offerLimitChoices();
      return;
    }
    final q = config.questions[_index];
    setState(() {
      _checked = true;
      _answers[_index] = _picked!;
    });
    await ref
        .read(progressProvider.notifier)
        .recordAnswer(q.id, _picked == q.answerIndex);
  }

  /// Free tier: weak-area drills are Pro, and one full mock exam per day.
  bool _limitHit() {
    if (!ref.read(billingProvider).gating) return false;
    if (config.proOnly) return true;
    return config.mode == QuizMode.exam &&
        ref.read(progressProvider).examsToday >= AppConfig.freeMocksPerDay;
  }

  void _next() {
    if (_index >= config.questions.length - 1) {
      _finish();
      return;
    }
    setState(() {
      _index++;
      _picked = config.mode == QuizMode.exam ? _answers[_index] : null;
      _checked = false;
    });
    _saveSnapshot();
  }

  Future<void> _finish() async {
    _timer?.cancel();
    final outcome = QuizOutcome(
      config: config,
      answers: Map.of(_answers),
      secondsUsed: config.timeLimitSec != null
          ? ((DateTime.now().millisecondsSinceEpoch - _startedMs) / 1000)
                .round()
                .clamp(0, config.timeLimitSec!)
          : _watch.elapsed.inSeconds,
    );
    await ref.read(resumeStoreProvider).clear();
    if (config.mode == QuizMode.exam) {
      // Exam answers only count toward stats once, at the end.
      final notifier = ref.read(progressProvider.notifier);
      for (final e in _answers.entries) {
        final q = config.questions[e.key];
        await notifier.recordAnswer(
          q.id,
          e.value == q.answerIndex,
          practice: false,
        );
      }
      await notifier.recordExam(
        ExamResult(
          categoryId: config.categoryId,
          correct: outcome.correctCount,
          total: config.questions.length,
          passed:
              outcome.correctCount >=
              (config.questions.length * AppConfig.passScore).ceil(),
          secondsUsed: outcome.secondsUsed,
          dateIso: DateTime.now().toIso8601String(),
        ),
      );
    }
    if (!mounted) return;
    context.pushReplacement('/results', extra: outcome);
    // Natural break: the quiz is finished and the results screen is up.
    FullScreenAds.maybeShowInterstitial();
  }

  Future<bool> _confirmQuit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('quitQuiz')),
        content: Text(ctx.tr('quitQuizBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tr('keepGoing')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('endSession')),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  String _fmtTime(int sec) =>
      '${(sec ~/ 60).toString().padLeft(2, '0')}:${(sec % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final q = config.questions[_index];
    final progress = ref.watch(progressProvider);
    final bookmarked = progress.bookmarks.contains(q.id);
    final isExam = config.mode == QuizMode.exam;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmQuit() && context.mounted) {
          await ref.read(resumeStoreProvider).clear();
          if (context.mounted) context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          // The id is what the table keys on; config.title is already the
          // caller's localised text for ids the table does not know.
          title: Text(context.cat(config.categoryId, config.title)),
          actions: [
            IconButton(
              icon: Icon(bookmarked ? Icons.bookmark : Icons.bookmark_border),
              onPressed: () =>
                  ref.read(progressProvider.notifier).toggleBookmark(q.id),
            ),
            if (_secondsLeft != null)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Text(
                    _fmtTime(_secondsLeft!),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: (_secondsLeft! < 60)
                          ? AppColors.wrong(context)
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
          ],
        ),
        body: Column(
          children: [
            LinearProgressIndicator(
              value: (_index + 1) / config.questions.length,
              minHeight: 4,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    context.tr('questionOf', {
                      'current': '${_index + 1}',
                      'total': '${config.questions.length}',
                    }),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          isolateRun(q.question, Directionality.of(context)),
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                height: 1.35,
                              ),
                        ),
                      ),
                      ReadAloudButton(
                        text:
                            '${q.question}. ${[for (var k = 0; k < q.choices.length; k++) '${String.fromCharCode(65 + k)}. ${q.choices[k]}'].join('. ')}',
                      ),
                    ],
                  ),
                  if (Localizations.localeOf(context).languageCode != 'en')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        context.tr('questionsEnglishNote'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 16),
                  for (var i = 0; i < q.choices.length; i++)
                    _ChoiceTile(
                      text: q.choices[i],
                      index: i,
                      picked: _picked == i,
                      checked: _checked,
                      isCorrect: i == q.answerIndex,
                      showResult: !isExam && _checked,
                      onTap: () => _pick(i),
                    ),
                  const NativeAdCard(),
                  if (!isExam && _checked) ...[
                    const SizedBox(height: 16),
                    _ExplanationCard(
                      correct: _picked == q.answerIndex,
                      question: q,
                    ),
                  ],
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: isExam
                      ? FilledButton(
                          onPressed: _picked == null ? null : _next,
                          child: Text(
                            _index == config.questions.length - 1
                                ? context.tr('finishQuiz')
                                : context.tr('nextQuestion'),
                          ),
                        )
                      : _checked
                      ? FilledButton(
                          onPressed: _next,
                          child: Text(
                            _index == config.questions.length - 1
                                ? context.tr('finishQuiz')
                                : context.tr('nextQuestion'),
                          ),
                        )
                      : FilledButton(
                          onPressed: _picked == null ? null : _check,
                          child: Text(context.tr('checkAnswer')),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.text,
    required this.index,
    required this.picked,
    required this.checked,
    required this.isCorrect,
    required this.showResult,
    required this.onTap,
  });

  final String text;
  final int index;
  final bool picked;
  final bool checked;
  final bool isCorrect;
  final bool showResult;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Color? border;
    Color? fill;
    IconData? icon;
    if (showResult) {
      if (isCorrect) {
        border = AppColors.correct(context);
        fill = AppColors.correctFill(context);
        icon = Icons.check_circle;
      } else if (picked) {
        border = AppColors.wrong(context);
        fill = AppColors.wrongFill(context);
        icon = Icons.cancel;
      }
    } else if (picked) {
      border = Theme.of(context).colorScheme.primary;
      fill = Theme.of(context).colorScheme.primary.withValues(alpha: 0.10);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: fill ?? Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: border ?? Theme.of(context).colorScheme.outlineVariant,
                width: border != null ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  margin: const EdgeInsetsDirectional.only(end: 12),
                  decoration: BoxDecoration(
                    color: (border ?? Theme.of(context).colorScheme.primary)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    String.fromCharCode(65 + index),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: border ?? Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(fontSize: 16, height: 1.3),
                    textDirection: TextDirection.ltr,
                  ),
                ),
                if (icon != null) ...[
                  const SizedBox(width: 8),
                  Icon(
                    icon,
                    size: 20,
                    color: isCorrect
                        ? AppColors.correct(context)
                        : AppColors.wrong(context),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExplanationCard extends StatelessWidget {
  const _ExplanationCard({required this.correct, required this.question});
  final bool correct;
  final Question question;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  correct ? Icons.check_circle : Icons.cancel,
                  size: 18,
                  color: correct
                      ? AppColors.correct(context)
                      : AppColors.wrong(context),
                ),
                const SizedBox(width: 6),
                Text(
                  correct
                      ? context.tr('correctAnswer')
                      : context.tr('wrongAnswer'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: correct
                        ? AppColors.correct(context)
                        : AppColors.wrong(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              context.tr('explanation'),
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 4),
            ExplanationText(question),
            const SizedBox(height: 10),
            Chip(
              avatar: const Icon(Icons.menu_book_outlined, size: 16),
              label: Text(
                isolateRun(
                  '${context.tr('sourceLabel')}: ${question.source}',
                  Directionality.of(context),
                ),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

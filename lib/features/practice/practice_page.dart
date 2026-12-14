import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/ads/banner_ad_bar.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/state/app_state.dart';
import '../../core/config/app_config.dart';
import '../../core/config/free_tier.dart';
import '../../core/billing/billing.dart';
import '../../core/ads/fullscreen_ads.dart';
import '../paywall/paywall_page.dart';
import '../quiz/session.dart';

/// Category list with per-category mode choice (all / unseen / missed).
class PracticePage extends ConsumerWidget {
  const PracticePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('practiceTitle'))),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const _SmartModes(),
                const SizedBox(height: 8),
                _FreeSummary(cats: cats),
                for (final c in cats) _PracticeTile(category: c),
              ],
            ),
          ),
          const BannerAdBar(),
        ],
      ),
    );
  }
}

class _PracticeTile extends ConsumerWidget {
  const _PracticeTile({required this.category});
  final QuizCategory category;

  Future<void> _start(
    BuildContext context,
    WidgetRef ref,
    List<Question> pool,
    String suffix,
  ) async {
    if (pool.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('emptyCategoryBody'))));
      return;
    }
    // A free user opens 35% of a bank, capped at 100 questions, plus whatever a
    // rewarded video unlocked today; the rest of the bank is Pro.
    final all =
        ref.read(categoryQuestionsProvider(category.id)).value ?? const [];
    final open = await gatedPool(
      all,
      pool,
      gating: ref.read(billingProvider).gating,
      bankId: category.id,
      idOf: (q) => q.id,
    );
    if (open.isEmpty) {
      if (!context.mounted) return;
      context.push('/paywall', extra: const PaywallArgs());
      return;
    }
    if (!context.mounted) return;
    ref.read(progressProvider.notifier).setLastCategory(category.id);
    context.push(
      '/quiz',
      extra: QuizConfig(
        title:
            '${context.cat(category.id, context.cat(category.id, category.title))}$suffix',
        questions: List.of(open)..shuffle(),
        mode: QuizMode.practice,
        categoryId: category.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questions =
        ref.watch(categoryQuestionsProvider(category.id)).value ?? const [];
    final progress = ref.watch(progressProvider);
    if (questions.isEmpty) {
      return Card(
        child: ListTile(
          title: Text(context.cat(category.id, category.title)),
          subtitle: Text(context.tr('comingSoon')),
          enabled: false,
        ),
      );
    }
    final unseen = questions
        .where((q) => !progress.attempts.containsKey(q.id))
        .toList();
    final missed = questions
        .where((q) => progress.missed.contains(q.id))
        .toList();
    final answered = questions.length - unseen.length;

    return Card(
      child: ExpansionTile(
        title: Text(context.cat(category.id, category.title)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('practiceTileSub', {
                'n': '${questions.length}',
                'a': '$answered',
                'm': '${missed.length}',
              }),
            ),
            if (ref.watch(billingProvider).gating) ...[
              const SizedBox(height: 4),
              _BankUnlockRow(bankId: category.id, count: questions.length),
            ],
          ],
        ),
        childrenPadding: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
        children: [
          Row(
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: questions.isEmpty ? 0 : answered / questions.length,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: () => _start(context, ref, questions, ''),
                child: Text(context.tr('practiceAll')),
              ),
              OutlinedButton(
                onPressed: unseen.isEmpty
                    ? null
                    : () => _start(
                        context,
                        ref,
                        unseen,
                        ' · ${context.tr('suffixNew')}',
                      ),
                child: Text(
                  '${context.tr('practiceUnseen')} (${unseen.length})',
                ),
              ),
              OutlinedButton(
                onPressed: missed.isEmpty
                    ? null
                    : () => _start(
                        context,
                        ref,
                        missed,
                        ' · ${context.tr('suffixMissed')}',
                      ),
                child: Text(
                  '${context.tr('practiceMissed')} (${missed.length})',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Cross-category study modes: random, hard, saved, diagnostic.
class _SmartModes extends ConsumerWidget {
  const _SmartModes();

  Future<void> _go(
    BuildContext context,
    WidgetRef ref,
    List<Question> all,
    String title,
    List<Question> pool, {
    QuizMode mode = QuizMode.practice,
    int? timeLimitSec,
    String categoryId = 'mixed',
    bool proOnly = false,
    int? take,
  }) async {
    // Mixed pools obey the same bank gate: a free user only draws from the
    // free part of each bank (plus today's rewarded unlocks).
    final open = proOnly
        ? pool
        : await gatedAll(
            pool,
            all,
            gating: ref.read(billingProvider).gating,
            idOf: (q) => q.id,
            categoryOf: (q) => q.categoryId,
          );
    if (!context.mounted) return;
    final picked = take == null ? open : _take(open, take);
    if (picked.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr('smartEmpty'))));
      return;
    }
    context.push(
      '/quiz',
      extra: QuizConfig(
        title: title,
        questions: picked,
        mode: mode,
        categoryId: categoryId,
        timeLimitSec: timeLimitSec,
        proOnly: proOnly,
      ),
    );
  }

  List<Question> _take(List<Question> pool, int n) {
    final copy = List<Question>.of(pool)..shuffle();
    return copy.take(n).toList();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(allQuestionsProvider).value ?? const <Question>[];
    final progress = ref.watch(progressProvider);

    List<Question> hard() {
      final scored = <Question>[
        for (final q in all)
          if ((progress.attempts[q.id] ?? 0) > 0 &&
              (progress.correct[q.id] ?? 0) / progress.attempts[q.id]! < 0.7)
            q,
      ];
      scored.sort((a, b) {
        final ra = (progress.correct[a.id] ?? 0) / progress.attempts[a.id]!;
        final rb = (progress.correct[b.id] ?? 0) / progress.attempts[b.id]!;
        return ra.compareTo(rb);
      });
      return scored.take(20).toList()..shuffle();
    }

    // Challenge: 20 timed questions from the user's weak spots (missed or
    // under 70% accuracy), padded with unseen questions.
    List<Question> challenge() {
      final weak = <Question>[
        for (final q in all)
          if (progress.missed.contains(q.id) ||
              ((progress.attempts[q.id] ?? 0) > 0 &&
                  (progress.correct[q.id] ?? 0) / progress.attempts[q.id]! <
                      0.7))
            q,
      ]..shuffle();
      final out = weak.take(20).toList();
      if (out.length < 20) {
        final unseen = [
          for (final q in all)
            if ((progress.attempts[q.id] ?? 0) == 0) q,
        ]..shuffle();
        out.addAll(unseen.take(20 - out.length));
      }
      return out..shuffle();
    }

    final badge =
        progress.exams
            .where(
              (e) =>
                  e.categoryId == 'challenge' &&
                  e.total > 0 &&
                  e.correct / e.total >= 0.9,
            )
            .length >=
        2;

    Widget tile(IconData icon, String title, String sub, VoidCallback onTap) {
      return Card(
        child: ListTile(
          leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
          title: Text(title),
          subtitle: Text(sub),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('smartModes'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        tile(
          Icons.shuffle,
          context.tr('smartRandom'),
          context.tr('smartRandomSub'),
          () =>
              _go(context, ref, all, context.tr('smartRandom'), all, take: 20),
        ),
        const SizedBox(height: 8),
        tile(
          Icons.whatshot_outlined,
          context.tr('smartHard'),
          context.tr('smartHardSub'),
          () => _go(
            context,
            ref,
            all,
            context.tr('smartHard'),
            hard(),
            proOnly: true,
          ),
        ),
        const SizedBox(height: 8),
        tile(
          Icons.bookmark_outline,
          context.tr('smartSaved'),
          context.tr('smartSavedSub'),
          () => _go(
            context,
            ref,
            all,
            context.tr('smartSaved'),
            (all.where((q) => progress.bookmarks.contains(q.id)).toList()
              ..shuffle()),
          ),
        ),
        const SizedBox(height: 8),
        tile(
          badge ? Icons.military_tech : Icons.bolt_outlined,
          context.tr('smartChallenge'),
          context.tr(badge ? 'smartChallengeBadge' : 'smartChallengeSub'),
          () => _go(
            context,
            ref,
            all,
            context.tr('smartChallenge'),
            challenge(),
            mode: QuizMode.exam,
            categoryId: 'challenge',
            timeLimitSec: 20 * AppConfig.examTimePerQuestionSec,
          ),
        ),
        const SizedBox(height: 8),
        tile(
          Icons.fact_check_outlined,
          context.tr('smartDiagnostic'),
          context.tr('smartDiagnosticSub'),
          () => _go(
            context,
            ref,
            all,
            context.tr('smartDiagnostic'),
            all,
            take: 30,
            mode: QuizMode.exam,
            timeLimitSec: 30 * AppConfig.examTimePerQuestionSec,
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// How many questions of this bank stay free and how many need Pro, plus the
/// opt-in rewarded entry: one video opens 10 more questions in this bank for
/// the rest of the day, capped so it can never open the whole bank.
class _BankUnlockRow extends ConsumerStatefulWidget {
  const _BankUnlockRow({required this.bankId, required this.count});
  final String bankId;
  final int count;

  @override
  ConsumerState<_BankUnlockRow> createState() => _BankUnlockRowState();
}

class _BankUnlockRowState extends ConsumerState<_BankUnlockRow> {
  int _unlocked = 0;
  int _videosLeft = BankUnlocks.kAdGrantsPerBankPerDay;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final n = await BankUnlocks.of(widget.bankId);
    final v = await BankUnlocks.grantsLeft(widget.bankId);
    if (mounted) {
      setState(() {
        _unlocked = n;
        _videosLeft = v;
      });
    }
  }

  Future<void> _watch() async {
    var earned = false;
    final shown = await FullScreenAds.showRewarded(
      onEarned: () => earned = true,
    );
    if (!shown || !earned) return;
    final free = freeCountFor(widget.count);
    final granted = await BankUnlocks.grant(
      widget.bankId,
      10,
      widget.count - free,
    );
    if (!mounted) return;
    await _load();
    if (!mounted || granted <= 0) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('bankUnlockDone', {'n': '$granted'}))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final free = freeCountFor(widget.count) + _unlocked;
    final paid = widget.count - free;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 14,
              color: cs.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                paid <= 0
                    ? context.tr('bankFreePart', {'n': '$free'})
                    : '${context.tr('bankFreePart', {'n': '$free'})} · '
                          '${context.tr('bankPaidPart', {'n': '$paid'})}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
        if (paid > 0 &&
            _videosLeft > 0 &&
            BankUnlocks.roomFor(
                  widget.count - freeCountFor(widget.count),
                  _unlocked,
                ) >
                0)
          TextButton.icon(
            onPressed: _watch,
            icon: const Icon(Icons.play_circle_outline, size: 18),
            label: Text(context.tr('bankUnlockAd')),
          ),
      ],
    );
  }
}

/// One line above the bank list: the whole free allowance and the whole paid
/// part, so the boundary is visible before the first question is opened.
class _FreeSummary extends ConsumerStatefulWidget {
  const _FreeSummary({required this.cats});
  final List<QuizCategory> cats;

  @override
  ConsumerState<_FreeSummary> createState() => _FreeSummaryState();
}

class _FreeSummaryState extends ConsumerState<_FreeSummary> {
  int _bonus = 0;

  @override
  void initState() {
    super.initState();
    _loadBonus();
  }

  /// Today's rewarded +10 answers (same keys the quiz page writes).
  Future<void> _loadBonus() async {
    final prefs = await SharedPreferences.getInstance();
    final n = DateTime.now();
    final today = '${n.year}-${n.month}-${n.day}';
    final b = prefs.getString('yds_practice_bonus_day') == today
        ? (prefs.getInt('yds_practice_bonus') ?? 0)
        : 0;
    if (mounted) setState(() => _bonus = b);
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(billingProvider).gating) return const SizedBox.shrink();
    var free = 0;
    var paid = 0;
    for (final c in widget.cats) {
      final n =
          (ref.watch(categoryQuestionsProvider(c.id)).value ?? const []).length;
      final f = freeCountFor(n);
      free += f;
      paid += n - f;
    }
    if (free == 0 && paid == 0) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final progress = ref.watch(progressProvider);
    final answersLeft =
        AppConfig.freePracticePerDay + _bonus - progress.practiceTodayCount;
    final mocksLeft = AppConfig.freeMocksPerDay - progress.examsToday;
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: cs.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lock_open_rounded, size: 16, color: cs.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  context.tr('practiceFreeLine', {
                    'free': '$free',
                    'paid': '$paid',
                  }),
                  style: style,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.only(left: 22),
            child: Text(
              context.tr('dailyLeftLine', {
                'n': '${answersLeft < 0 ? 0 : answersLeft}',
                'm': '${mocksLeft < 0 ? 0 : mocksLeft}',
              }),
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

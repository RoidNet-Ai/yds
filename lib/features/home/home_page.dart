import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ads/banner_ad_bar.dart';
import '../../core/billing/billing.dart';
import '../../core/config/free_tier.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../quiz/session.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  static const Map<String, IconData> _icons = {
    'menu_book': Icons.menu_book,
    'school': Icons.school,
    'edit_note': Icons.edit_note,
    'auto_stories': Icons.auto_stories,
    'quiz': Icons.quiz,
    'workspace_premium': Icons.workspace_premium,
    'psychology': Icons.psychology,
    'military_tech': Icons.military_tech,
    'emoji_objects': Icons.emoji_objects,
    'diamond': Icons.diamond,
    'stars': Icons.stars,
    'flag': Icons.flag,
    'verified': Icons.verified,
    'emoji_events': Icons.emoji_events,
    'hearing': Icons.hearing,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(progressProvider);
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final allAsync = ref.watch(allQuestionsProvider);
    final total = allAsync.value?.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('appName')),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/search'),
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart),
            onPressed: () => context.push('/stats'),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12, left: 4, right: 4),
                  child: Text(
                    context.tr('homeGreeting'),
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                _Hero(
                  progress: progress,
                  total: total,
                  onContinue: () async {
                    final id = cats.any((c) => c.id == progress.lastCategory)
                        ? progress.lastCategory
                        : (cats.isNotEmpty ? cats.first.id : '');
                    if (id.isEmpty) return;
                    final c = cats.firstWhere((c) => c.id == id);
                    final qs =
                        ref.read(categoryQuestionsProvider(id)).value ??
                        const <Question>[];
                    if (qs.isEmpty) return;
                    final open = await gatedPool(
                      qs,
                      qs,
                      gating: ref.read(billingProvider).gating,
                      bankId: c.id,
                      idOf: (q) => q.id,
                    );
                    if (!context.mounted) return;
                    context.push(
                      '/quiz',
                      extra: QuizConfig(
                        title: context.cat(c.id, c.title),
                        questions: List.of(open)..shuffle(),
                        mode: QuizMode.practice,
                        categoryId: c.id,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.timer_outlined,
                        tint: const Color(0xFF00838F),
                        label: context.tr('homeQuickExam'),
                        onTap: () => context.push('/exam'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.replay_outlined,
                        tint: const Color(0xFFE0603A),
                        label: context.tr('homeQuickMissed'),
                        onTap: () => context.push('/review'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.wb_sunny_outlined,
                        tint: const Color(0xFFE0A100),
                        label: context.tr('homeQuickDaily'),
                        onTap: () async {
                          final allAll = allAsync.value ?? const <Question>[];
                          if (allAll.isEmpty) return;
                          // The daily question also comes from the open
                          // (free) part for a free user.
                          final all = await gatedAll(
                            allAll,
                            allAll,
                            gating: ref.read(billingProvider).gating,
                            idOf: (q) => q.id,
                            categoryOf: (q) => q.categoryId,
                          );
                          if (!context.mounted || all.isEmpty) return;
                          // Same question all day: index from the calendar date.
                          final now = DateTime.now();
                          final day =
                              DateTime(
                                now.year,
                                now.month,
                                now.day,
                              ).millisecondsSinceEpoch ~/
                              86400000;
                          final q = all[(day * 7919) % all.length];
                          context.push(
                            '/quiz',
                            extra: QuizConfig(
                              title: context.tr('homeQuickDaily'),
                              questions: [q],
                              mode: QuizMode.practice,
                              categoryId: 'daily',
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.event_note_outlined,
                        tint: const Color(0xFF6A5ACD),
                        label: context.tr('planTitle'),
                        onTap: () => context.push('/plan'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.menu_book_outlined,
                        tint: const Color(0xFF2E9E5B),
                        label: context.tr('glossaryTitle'),
                        onTap: () => context.push('/glossary'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  context.tr('homeCategories'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final c in cats) ...[
                  _CategoryTile(category: c, icons: _icons),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
          const BannerAdBar(),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.tint,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: tint, size: 24),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.progress,
    required this.total,
    required this.onContinue,
  });
  final ProgressData progress;
  final int total;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final frac = total == 0
        ? 0.0
        : (progress.answeredCount / total).clamp(0.0, 1.0);
    final pct = (frac * 100).round();
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.heroA, AppColors.heroB],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 92,
                height: 92,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: frac,
                        strokeWidth: 9,
                        strokeCap: StrokeCap.round,
                        backgroundColor: Colors.white24,
                        color: AppColors.gold,
                      ),
                    ),
                    Text(
                      '$pct%',
                      style: t.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('homeReadiness'),
                      style: t.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      progress.answeredCount == 0
                          ? context.tr('homeOfBankNone')
                          : context.tr('homeOfBank', {
                              'done': '${progress.answeredCount}',
                              'total': '$total',
                            }),
                      style: t.bodyMedium?.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${context.tr('homeDailyProgress', {'done': '${progress.todayCount}', 'goal': '${progress.dailyGoal}'})}'
                      '${progress.streak == 0 ? '' : '  ·  ${context.tr('homeStreak', {'n': '${progress.streak}'})}'}',
                      style: t.bodySmall?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.heroA,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: onContinue,
              icon: const Icon(Icons.play_arrow_rounded, size: 26),
              label: Text(
                context.tr('homeContinue'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryTile extends ConsumerWidget {
  const _CategoryTile({required this.category, required this.icons});
  final QuizCategory category;
  final Map<String, IconData> icons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questions =
        ref.watch(categoryQuestionsProvider(category.id)).value ?? const [];
    final progress = ref.watch(progressProvider);
    final answered = questions
        .where((q) => progress.attempts.containsKey(q.id))
        .length;
    final empty = questions.isEmpty;
    final allSample = questions.isNotEmpty && questions.every((q) => q.sample);

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color:
                (empty
                        ? Theme.of(context).disabledColor
                        : Theme.of(context).colorScheme.primary)
                    .withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            icons[category.icon] ?? Icons.school,
            color: empty
                ? Theme.of(context).disabledColor
                : Theme.of(context).colorScheme.primary,
          ),
        ),
        title: Row(
          children: [
            Flexible(child: Text(context.cat(category.id, category.title))),
            if (ref.watch(billingProvider).gating) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.lock_outline_rounded,
                size: 16,
                color: Theme.of(context).colorScheme.primary,
              ),
            ],
            if (allSample) ...[
              const SizedBox(width: 6),
              Chip(
                label: Text(context.tr('sampleTag')),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ],
        ),
        subtitle: Text(
          empty
              ? context.tr('comingSoon')
              : context.tr('questionsCount', {'n': '${questions.length}'}) +
                    (answered > 0
                        ? '  ·  ${context.tr('doneN', {'n': '$answered'})}'
                        : '') +
                    (ref.watch(billingProvider).gating
                        ? '\n${context.tr('bankFreePart', {'n': '${freeCountFor(questions.length)}'})} · ${context.tr('bankPaidPart', {'n': '${questions.length - freeCountFor(questions.length)}'})}'
                        : ''),
        ),
        trailing: empty
            ? null
            : _AccuracyBadge(questions: questions, progress: progress),
        onTap: empty
            ? () => ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(context.tr('emptyCategoryBody'))),
              )
            : () async {
                ref
                    .read(progressProvider.notifier)
                    .setLastCategory(category.id);
                final open = await gatedPool(
                  questions,
                  questions,
                  gating: ref.read(billingProvider).gating,
                  bankId: category.id,
                  idOf: (q) => q.id,
                );
                if (!context.mounted) return;
                context.push(
                  '/quiz',
                  extra: QuizConfig(
                    title: context.cat(category.id, category.title),
                    questions: List.of(open)..shuffle(),
                    mode: QuizMode.practice,
                    categoryId: category.id,
                  ),
                );
              },
      ),
    );
  }
}

/// Per-category accuracy chip: icon + percent, so colour is never the only
/// signal. Hidden until at least one question was answered.
class _AccuracyBadge extends StatelessWidget {
  const _AccuracyBadge({required this.questions, required this.progress});
  final List<Question> questions;
  final ProgressData progress;

  @override
  Widget build(BuildContext context) {
    var attempts = 0;
    var correct = 0;
    for (final q in questions) {
      attempts += progress.attempts[q.id] ?? 0;
      correct += progress.correct[q.id] ?? 0;
    }
    if (attempts == 0) return const Icon(Icons.chevron_right);
    final pct = (correct / attempts * 100).round();
    final Color color;
    final IconData icon;
    if (pct >= 90) {
      color = AppColors.correct(context);
      icon = Icons.check_circle;
    } else if (pct >= 70) {
      color = AppColors.warning(context);
      icon = Icons.timelapse;
    } else {
      color = AppColors.wrong(context);
      icon = Icons.error_outline;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 4),
        Text(
          '$pct%',
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
        const Icon(Icons.chevron_right),
      ],
    );
  }
}

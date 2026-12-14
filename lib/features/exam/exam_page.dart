import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/billing/billing.dart';
import '../../core/config/app_config.dart';
import '../../core/config/free_tier.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/plan/plan_state.dart';
import '../../core/plan/resume_store.dart';
import '../../core/state/app_state.dart';
import '../quiz/session.dart';

/// Exam simulator: timed sessions with no feedback until the end.
class ExamPage extends ConsumerWidget {
  const ExamPage({super.key});

  List<Question> _pick(List<Question> pool, int n) {
    final copy = List<Question>.of(pool)..shuffle();
    return copy.take(n).toList();
  }

  int _timeFor(int n) => n * AppConfig.examTimePerQuestionSec;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final allAsync = ref.watch(allQuestionsProvider);
    final all = allAsync.value ?? const <Question>[];

    ref.watch(progressProvider); // rebuild after a finished exam

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('examTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            context.tr('examSubtitle', {
              'pct': '${(AppConfig.passScore * 100).round()}',
            }),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          const _ResumeCard(),
          if (all.isNotEmpty)
            _ExamTile(
              title: context.tr('examAllMixed'),
              count: all.length < 50 ? all.length : 50,
              timeSec: _timeFor(all.length < 50 ? all.length : 50),
              icon: Icons.shuffle,
              onTap: () async {
                // A free mock draws only from the free part of each bank.
                final open = await gatedAll(
                  all,
                  all,
                  gating: ref.read(billingProvider).gating,
                  idOf: (q) => q.id,
                  categoryOf: (q) => q.categoryId,
                );
                if (!context.mounted || open.isEmpty) return;
                final n = open.length < 50 ? open.length : 50;
                context.push(
                  '/quiz',
                  extra: QuizConfig(
                    title: context.tr('examAllMixed'),
                    questions: _pick(open, n),
                    mode: QuizMode.exam,
                    categoryId: 'mixed',
                    timeLimitSec: _timeFor(n),
                  ),
                );
              },
            ),
          for (final c in cats)
            _CategoryExamTile(category: c, pick: _pick, timeFor: _timeFor),
        ],
      ),
    );
  }
}

class _CategoryExamTile extends ConsumerWidget {
  const _CategoryExamTile({
    required this.category,
    required this.pick,
    required this.timeFor,
  });
  final QuizCategory category;
  final List<Question> Function(List<Question>, int) pick;
  final int Function(int) timeFor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final questions =
        ref.watch(categoryQuestionsProvider(category.id)).value ?? const [];
    if (questions.isEmpty) return const SizedBox.shrink();
    final gating = ref.watch(billingProvider).gating;
    final openCount = gating
        ? freeCountFor(questions.length)
        : questions.length;
    final n = openCount < 20 ? openCount : 20;
    return _ExamTile(
      title: context.cat(category.id, category.title),
      count: n,
      timeSec: timeFor(n),
      icon: Icons.assignment_outlined,
      onTap: () async {
        final open = await gatedPool(
          questions,
          questions,
          gating: gating,
          bankId: category.id,
          idOf: (q) => q.id,
        );
        if (!context.mounted || open.isEmpty) return;
        final m = open.length < 20 ? open.length : 20;
        context.push(
          '/quiz',
          extra: QuizConfig(
            title:
                '${context.cat(category.id, context.cat(category.id, category.title))} ${context.tr('examSuffix')}',
            questions: pick(open, m),
            mode: QuizMode.exam,
            categoryId: category.id,
            timeLimitSec: timeFor(m),
          ),
        );
      },
    );
  }
}

class _ExamTile extends StatelessWidget {
  const _ExamTile({
    required this.title,
    required this.count,
    required this.timeSec,
    required this.icon,
    required this.onTap,
  });
  final String title;
  final int count;
  final int timeSec;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final countStr = context.tr('examQuestions', {'n': '$count'});
    final minStr = context.tr('examMinutes', {
      'n': '${(timeSec / 60).round()}',
    });
    return Card(
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title),
        subtitle: Text('$countStr  ·  $minStr'),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

/// Offers to continue a timed exam that was interrupted (crash, kill or
/// leaving the app). The saved copy is updated after every answer.
class _ResumeCard extends ConsumerStatefulWidget {
  const _ResumeCard();

  @override
  ConsumerState<_ResumeCard> createState() => _ResumeCardState();
}

class _ResumeCardState extends ConsumerState<_ResumeCard> {
  Future<void> _resume(ExamSnapshot snap) async {
    final repo = ref.read(questionRepositoryProvider);
    final all = await repo.allQuestions();
    final byId = {for (final q in all) q.id: q};
    final qs = <Question>[];
    for (final id in snap.questionIds) {
      final q = byId[id];
      if (q == null) {
        await ref.read(resumeStoreProvider).clear();
        if (mounted) setState(() {});
        return;
      }
      qs.add(q);
    }
    if (!mounted) return;
    await context.push(
      '/quiz',
      extra: QuizConfig(
        title: snap.title,
        questions: qs,
        mode: QuizMode.exam,
        categoryId: snap.categoryId,
        timeLimitSec: snap.limitSec,
        resume: snap,
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final snap = ref.read(resumeStoreProvider).load();
    if (snap == null) return const SizedBox.shrink();
    final left = snap.secondsLeft();
    final body = left <= 0
        ? context.tr('examResumeTimeUp')
        : context.tr('examResumeBody', {
            'done': '${snap.answers.length}',
            'total': '${snap.questionIds.length}',
            'min': '${(left / 60).ceil()}',
          });
    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: ListTile(
        leading: const Icon(Icons.restore),
        title: Text(context.tr('examResumeTitle')),
        subtitle: Text(body),
        trailing: Wrap(
          spacing: 4,
          children: [
            TextButton(
              onPressed: () async {
                await ref.read(resumeStoreProvider).clear();
                if (mounted) setState(() {});
              },
              child: Text(context.tr('examResumeDiscard')),
            ),
            FilledButton(
              onPressed: () => _resume(snap),
              child: Text(context.tr('examResumeBtn')),
            ),
          ],
        ),
      ),
    );
  }
}

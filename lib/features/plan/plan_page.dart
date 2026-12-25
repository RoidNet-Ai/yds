import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/billing/billing.dart';
import '../../core/config/free_tier.dart';
import '../../core/data/question_repository.dart';
import '../../core/l10n/num_format.dart';
import '../../core/l10n/strings.dart';
import '../../core/models/question.dart';
import '../../core/plan/plan_state.dart';
import '../../core/plan/readiness.dart';
import '../../core/plan/reminder_service.dart';
import '../../core/state/app_state.dart';
import '../quiz/session.dart';
import '../../core/format.dart';

/// Computes readiness from the loaded bank and the progress record.
final readinessProvider = FutureProvider<Readiness>((ref) async {
  final progress = ref.watch(progressProvider);
  final repo = ref.watch(questionRepositoryProvider);
  final cats = await repo.categories();
  final bank = <String, List<Question>>{};
  for (final c in cats) {
    bank[c.id] = await repo.questionsFor(c.id);
  }
  return computeReadiness(progress: progress, categories: cats, bank: bank);
});

class PlanPage extends ConsumerWidget {
  const PlanPage({super.key});

  Future<void> _applyReminder(
    BuildContext context,
    WidgetRef ref,
    bool on,
    int goal,
  ) async {
    final plan = ref.read(planProvider);
    final notifier = ref.read(planProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final denied = context.tr('planReminderDenied');
    final title = context.tr('appName');
    final body = context.tr('planReminderBody', {'n': '$goal'});
    final channel = context.tr('planReminderChannel');
    if (!on) {
      await ReminderService.instance.cancel();
      await notifier.setReminder(false);
      return;
    }
    final ok = await ReminderService.instance.requestPermission();
    if (!ok) {
      await notifier.setReminder(false);
      messenger.showSnackBar(SnackBar(content: Text(denied)));
      return;
    }
    final scheduled = await ReminderService.instance.schedule(
      hour: plan.reminderHour,
      minute: plan.reminderMinute,
      title: title,
      body: body,
      channelName: channel,
    );
    if (!scheduled) {
      await notifier.setReminder(false);
      messenger.showSnackBar(SnackBar(content: Text(denied)));
      return;
    }
    await notifier.setReminder(true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final plan = ref.watch(planProvider);
    final progress = ref.watch(progressProvider);
    final readiness = ref.watch(readinessProvider).value;
    final total = ref.watch(allQuestionsProvider).value?.length ?? 0;
    final days = plan.daysLeft();
    final mastered = progress.answeredCount - progress.missed.length;
    final goal = suggestedDailyGoal(
      bankSize: total,
      mastered: mastered < 0 ? 0 : mastered,
      daysLeft: days,
    );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('planTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('planReadiness'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${readiness?.percent ?? 0}%',
                    key: const Key('readiness_percent'),
                    style: theme.textTheme.displaySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr('planReadinessNote'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event),
                  title: Text(context.tr('planExamDate')),
                  subtitle: Text(
                    plan.examDate == null
                        ? context.tr('planNoDate')
                        : context.tr('planDaysLeft', {'n': '${days ?? 0}'}),
                  ),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      if (plan.examDate != null)
                        IconButton(
                          tooltip: context.tr('planClearDate'),
                          icon: const Icon(Icons.close),
                          onPressed: () =>
                              ref.read(planProvider.notifier).setExamDate(null),
                        ),
                      FilledButton.tonal(
                        onPressed: () async {
                          final now = DateTime.now();
                          final picked = await showDatePicker(
                            context: context,
                            initialDate:
                                plan.examDate ??
                                now.add(const Duration(days: 30)),
                            firstDate: DateTime(now.year, now.month, now.day),
                            lastDate: now.add(const Duration(days: 730)),
                          );
                          if (picked != null) {
                            await ref
                                .read(planProvider.notifier)
                                .setExamDate(picked);
                          }
                        },
                        child: Text(context.tr('planPickDate')),
                      ),
                    ],
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: Text(context.tr('planSuggested', {'n': '$goal'})),
                  subtitle: Text(
                    context.tr('planSuggestedNote', {
                      'goal': '${progress.dailyGoal}',
                    }),
                  ),
                  trailing: TextButton(
                    onPressed: () =>
                        ref.read(progressProvider.notifier).setDailyGoal(goal),
                    child: Text(context.tr('planUseGoal')),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  key: const Key('reminder_switch'),
                  secondary: const Icon(Icons.notifications_outlined),
                  title: Text(context.tr('planReminder')),
                  subtitle: Text(context.tr('planReminderNote')),
                  value: plan.reminderOn,
                  onChanged: (v) => _applyReminder(context, ref, v, goal),
                ),
                if (plan.reminderOn)
                  ListTile(
                    leading: const Icon(Icons.schedule),
                    title: Text(
                      latinDigits(
                        formatTime(
                            context,
                            TimeOfDay(
                            hour: plan.reminderHour,
                            minute: plan.reminderMinute,
                            ),
                            Localizations.localeOf(context).languageCode,
                        ),
                      ),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final t = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(
                            hour: plan.reminderHour,
                            minute: plan.reminderMinute,
                          ),
                        );
                        if (t != null && context.mounted) {
                          await ref
                              .read(planProvider.notifier)
                              .setReminder(
                                true,
                                hour: t.hour,
                                minute: t.minute,
                              );
                          if (context.mounted) {
                            await _applyReminder(context, ref, true, goal);
                          }
                        }
                      },
                      child: Text(context.tr('planChangeTime')),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(context.tr('planWeak'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (readiness == null || readiness.weakest.isEmpty)
            Text(context.tr('planNoTopics'))
          else
            for (final t in readiness.weakest.take(3)) _WeakTile(stat: t),
          const SizedBox(height: 16),
          Text(context.tr('planTopics'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (readiness != null)
            for (final t in readiness.topics.where((t) => t.bankSize > 0))
              _TopicBar(stat: t),
        ],
      ),
    );
  }
}

class _WeakTile extends ConsumerWidget {
  const _WeakTile({required this.stat});
  final TopicStat stat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final cat = cats.where((c) => c.id == stat.categoryId).firstOrNull;
    final title = context.cat(stat.categoryId, cat?.title ?? stat.categoryId);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.trending_up),
        title: Text(title),
        subtitle: Text(
          context.tr('planTopicLine', {
            'pct': '${(stat.score * 100).round()}',
            'seen': '${stat.answered}',
            'total': '${stat.bankSize}',
          }),
        ),
        trailing: FilledButton.tonal(
          onPressed: () async {
            final bank = await ref
                .read(questionRepositoryProvider)
                .questionsFor(stat.categoryId);
            final open = await gatedPool(
              bank,
              bank,
              gating: ref.read(billingProvider).gating,
              bankId: stat.categoryId,
              idOf: (q) => q.id,
            );
            final qs = List<Question>.of(open)..shuffle();
            if (!context.mounted) return;
            context.push(
              '/quiz',
              extra: QuizConfig(
                title: title,
                questions: qs.take(15).toList(),
                mode: QuizMode.practice,
                categoryId: stat.categoryId,
              ),
            );
          },
          child: Text(context.tr('planPractice')),
        ),
      ),
    );
  }
}

class _TopicBar extends ConsumerWidget {
  const _TopicBar({required this.stat});
  final TopicStat stat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cats = ref.watch(categoriesProvider).value ?? const <QuizCategory>[];
    final cat = cats.where((c) => c.id == stat.categoryId).firstOrNull;
    final title = context.cat(stat.categoryId, cat?.title ?? stat.categoryId);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(title)),
              Text('${(stat.score * 100).round()}%'),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: stat.score,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }
}

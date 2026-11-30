import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/app_state.dart';
import 'resume_store.dart';

/// Study plan settings: exam date and daily reminder. Stored under its own
/// preference keys so the main progress record is untouched.
class PlanData {
  const PlanData({
    this.examDateIso = '',
    this.reminderOn = false,
    this.reminderHour = 19,
    this.reminderMinute = 0,
  });

  /// 'yyyy-MM-dd' or '' when not set.
  final String examDateIso;
  final bool reminderOn;
  final int reminderHour;
  final int reminderMinute;

  DateTime? get examDate =>
      examDateIso.isEmpty ? null : DateTime.tryParse(examDateIso);

  /// Whole days from today until the exam date (never negative), or null.
  int? daysLeft([DateTime? now]) {
    final d = examDate;
    if (d == null) return null;
    final n = now ?? DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final diff = DateTime(d.year, d.month, d.day).difference(today).inDays;
    return diff < 0 ? 0 : diff;
  }

  PlanData copyWith(
          {String? examDateIso,
          bool? reminderOn,
          int? reminderHour,
          int? reminderMinute}) =>
      PlanData(
        examDateIso: examDateIso ?? this.examDateIso,
        reminderOn: reminderOn ?? this.reminderOn,
        reminderHour: reminderHour ?? this.reminderHour,
        reminderMinute: reminderMinute ?? this.reminderMinute,
      );
}

class PlanNotifier extends Notifier<PlanData> {
  @override
  PlanData build() {
    final p = ref.watch(prefsProvider);
    return PlanData(
      examDateIso: p.getString('plan_exam_date') ?? '',
      reminderOn: p.getBool('plan_reminder_on') ?? false,
      reminderHour: p.getInt('plan_reminder_hour') ?? 19,
      reminderMinute: p.getInt('plan_reminder_minute') ?? 0,
    );
  }

  Future<void> _save() async {
    final p = ref.read(prefsProvider);
    final s = state;
    await p.setString('plan_exam_date', s.examDateIso);
    await p.setBool('plan_reminder_on', s.reminderOn);
    await p.setInt('plan_reminder_hour', s.reminderHour);
    await p.setInt('plan_reminder_minute', s.reminderMinute);
  }

  Future<void> setExamDate(DateTime? d) async {
    String iso = '';
    if (d != null) {
      iso = '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';
    }
    state = state.copyWith(examDateIso: iso);
    await _save();
  }

  Future<void> setReminder(bool on, {int? hour, int? minute}) async {
    state = state.copyWith(
        reminderOn: on, reminderHour: hour, reminderMinute: minute);
    await _save();
  }
}

final planProvider =
    NotifierProvider<PlanNotifier, PlanData>(PlanNotifier.new);

final resumeStoreProvider =
    Provider<ResumeStore>((ref) => ResumeStore(ref.watch(prefsProvider)));

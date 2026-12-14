import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yds/features/settings/settings_page.dart';
import 'package:yds/core/models/question.dart';
import 'package:yds/core/plan/plan_state.dart';
import 'package:yds/core/plan/readiness.dart';
import 'package:yds/core/plan/reminder_service.dart';
import 'package:yds/core/plan/resume_store.dart';
import 'package:yds/core/state/app_state.dart';
import 'package:yds/features/quiz/quiz_page.dart';
import 'package:yds/features/quiz/session.dart';

Question _q(String id, List<String> choices, int a) => Question(
  id: id,
  categoryId: 'loadcalc',
  question: 'Question $id?',
  choices: choices,
  answerIndex: a,
  explanation: 'Because.',
  source: 'test',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('snapshot survives a save and load round trip', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = ResumeStore(prefs);
    expect(store.load(), isNull);
    await store.save(
      const ExamSnapshot(
        title: 'Mock',
        categoryId: 'loadcalc',
        questionIds: ['a', 'b'],
        index: 1,
        answers: {'a': 'Two'},
        deadlineMs: 9999999999999,
        limitSec: 600,
        startedMs: 1,
      ),
    );
    final back = ResumeStore(prefs).load()!;
    expect(back.index, 1);
    expect(back.answers['a'], 'Two');
    expect(back.questionIds, ['a', 'b']);
    await store.clear();
    expect(store.load(), isNull);
  });

  testWidgets('resume restores answers even when choices are reshuffled', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final deadline = DateTime.now().millisecondsSinceEpoch + 300000;
    // Saved when the choices were shown as [One, Two, Three].
    final snap = ExamSnapshot(
      title: 'Mock',
      categoryId: 'loadcalc',
      questionIds: const ['a', 'b'],
      index: 1,
      answers: const {'a': 'Three'},
      deadlineMs: deadline,
      limitSec: 600,
      startedMs: deadline - 300000,
    );
    // New load shuffled them to [Three, One, Two].
    final cfg = QuizConfig(
      title: 'Mock',
      questions: [
        _q('a', ['Three', 'One', 'Two'], 0),
        _q('b', ['X', 'Y', 'Z'], 1),
      ],
      mode: QuizMode.exam,
      categoryId: 'loadcalc',
      timeLimitSec: 600,
      resume: snap,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: MaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('en'), Locale('ar')],
          home: QuizPage(config: cfg),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    // Resumed on question 2.
    expect(find.text('Question b?'), findsOneWidget);
    // The saved copy was rewritten, with the answer mapped to the new index.
    final saved = ResumeStore(prefs).load()!;
    expect(saved.index, 1);
    expect(saved.answers['a'], 'Three');
    expect(saved.deadlineMs, deadline);
    // Choose an answer: it is persisted at once.
    await tester.tap(find.text('Y'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(ResumeStore(prefs).load()!.answers['b'], 'Y');
    // Leave the page without finishing (crash): snapshot is still there.
    await tester.pumpWidget(const SizedBox());
    expect(ResumeStore(prefs).load(), isNotNull);
  });

  testWidgets('a deadline that already passed finishes the exam', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final past = DateTime.now().millisecondsSinceEpoch - 5000;
    final snap = ExamSnapshot(
      title: 'Mock',
      categoryId: 'loadcalc',
      questionIds: const ['a'],
      index: 0,
      answers: const {'a': 'One'},
      deadlineMs: past,
      limitSec: 60,
      startedMs: past - 60000,
    );
    await prefs.setString('exam_resume_v1', jsonEncode(snap.toJson()));
    final cfg = QuizConfig(
      title: 'Mock',
      questions: [
        _q('a', ['One', 'Two'], 0),
      ],
      mode: QuizMode.exam,
      timeLimitSec: 60,
      resume: snap,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: MaterialApp.router(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('en'), Locale('ar')],
          routerConfig: GoRouter(
            routes: [
              GoRoute(
                path: '/',
                builder: (_, _) => QuizPage(config: cfg),
              ),
              GoRoute(path: '/results', builder: (_, _) => const SizedBox()),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(ResumeStore(prefs).load(), isNull);
  });

  test('readiness is zero with no history and rises with accuracy', () {
    final cats = [
      const QuizCategory(
        id: 'loadcalc',
        title: 'L',
        subtitle: '',
        icon: 'x',
        weight: 1,
      ),
    ];
    final bank = {
      'loadcalc': [
        for (var i = 0; i < 10; i++) _q('q$i', ['a', 'b'], 0),
      ],
    };
    final empty = computeReadiness(
      progress: const ProgressData(),
      categories: cats,
      bank: bank,
    );
    expect(empty.percent, 0);
    final good = computeReadiness(
      progress: ProgressData(
        attempts: {for (var i = 0; i < 10; i++) 'q$i': 1},
        correct: {for (var i = 0; i < 10; i++) 'q$i': 1},
      ),
      categories: cats,
      bank: bank,
    );
    expect(good.percent, greaterThan(80));
  });

  test('daily goal grows as the exam gets closer', () {
    final far = suggestedDailyGoal(bankSize: 100, mastered: 0, daysLeft: 50);
    final near = suggestedDailyGoal(bankSize: 100, mastered: 0, daysLeft: 5);
    expect(near, greaterThan(far));
  });

  test('reminder calls never throw without a device', () async {
    final svc = ReminderService.instance;
    expect(await svc.requestPermission(), isA<bool>());
    expect(
      await svc.schedule(
        hour: 19,
        minute: 0,
        title: 't',
        body: 'b',
        channelName: 'c',
      ),
      isA<bool>(),
    );
    await svc.cancel();
  });

  test('plan days left counts from today', () {
    final d = DateTime.now().add(const Duration(days: 10));
    final iso =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    expect(PlanData(examDateIso: iso).daysLeft(), 10);
    expect(const PlanData().daysLeft(), isNull);
  });

  testWidgets('Arabic can be chosen in the real language selector', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2400, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'progress_v1': jsonEncode({
        'onboarded': true,
        'disclaimerAccepted': true,
        'localeCode': 'en',
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [prefsProvider.overrideWithValue(prefs)],
        child: Consumer(
          builder: (context, ref, _) {
            final code = ref.watch(progressProvider).localeCode;
            return MaterialApp(
              // Same locale wiring as SolarCourseApp.
              locale: code == 'system' ? null : Locale(code),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: const SettingsPage(),
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byType(DropdownButton<String>).first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('العربية').last);
    await tester.pump(const Duration(milliseconds: 500));
    final ctx = tester.element(find.byType(Scaffold).first);
    expect(Localizations.localeOf(ctx).languageCode, 'ar');
    expect(find.text('Language'), findsNothing);
  });
}

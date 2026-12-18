import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'state/app_state.dart';

/// Store rating request, value-moment rule (Muhammad, 2026-12-18):
/// ask only after a real value moment (a finished quiz/exam with a
/// good result), never at first open, never at launch, never during a
/// task. No incentives and no satisfaction pre-screening. Official
/// Google/Apple UI first with a short timeout; if it does not respond,
/// skip silently — the manual rate button in settings opens the store
/// page. It must never block the app. At most once per 90 days and at
/// most 3 times ever.
bool reviewPromptEligible({
  required bool passed,
  required int pct,
  required int shownCount,
  required int lastShownMs,
  required int nowMs,
}) {
  if (!passed || pct < 70) return false;
  if (shownCount >= 3) return false;
  const ninetyDaysMs = 90 * 24 * 60 * 60 * 1000;
  if (lastShownMs > 0 && nowMs - lastShownMs < ninetyDaysMs) return false;
  return true;
}

Future<void> maybeAskReviewAfterValue(
  SharedPreferences prefs, {
  required bool passed,
  required int pct,
}) async {
  try {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final eligible = reviewPromptEligible(
      passed: passed,
      pct: pct,
      shownCount: prefs.getInt('review_prompt_count') ?? 0,
      lastShownMs: prefs.getInt('review_prompt_last_ms') ?? 0,
      nowMs: nowMs,
    );
    if (!eligible) return;
    await prefs.setInt(
      'review_prompt_count',
      (prefs.getInt('review_prompt_count') ?? 0) + 1,
    );
    await prefs.setInt('review_prompt_last_ms', nowMs);
    final r = InAppReview.instance;
    final available = await r.isAvailable().timeout(
      const Duration(seconds: 3),
      onTimeout: () => false,
    );
    if (!available) return;
    await r.requestReview().timeout(
      const Duration(seconds: 3),
      onTimeout: () {},
    );
  } catch (_) {
    // Rating request is best-effort only; never block the app.
  }
}

/// Place inside a results screen. Fires a few seconds after a good
/// result is on screen, only while that screen is still current (so it
/// never covers the paywall or another task).
class ValueMomentReviewTrigger extends ConsumerStatefulWidget {
  const ValueMomentReviewTrigger({
    super.key,
    required this.passed,
    required this.pct,
  });
  final bool passed;
  final int pct;

  @override
  ConsumerState<ValueMomentReviewTrigger> createState() =>
      _ValueMomentReviewTriggerState();
}

class _ValueMomentReviewTriggerState
    extends ConsumerState<ValueMomentReviewTrigger> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 6), () async {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent != true) return;
      await maybeAskReviewAfterValue(
        ref.read(prefsProvider),
        passed: widget.passed,
        pct: widget.pct,
      );
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

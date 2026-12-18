import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Entry point. CI runs analyze and the full suite on every push to main
// (.github/workflows/ci.yml), including the shared locale-completeness guard.
import 'app.dart';
import 'core/ads/fullscreen_ads.dart';
import 'core/ads/ad_config.dart';
import 'core/config/app_config.dart';
import 'core/reminders/reminders.dart';
import 'core/state/app_state.dart';

class _AdLifecycle extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) FullScreenAds.onAppPaused();
    if (state == AppLifecycleState.resumed) FullScreenAds.onAppResumed();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  // Store review prompt: never on the 2nd open and never at launch.
  // Muhammad's 2026-12-18 report: the prompt 3 seconds into the second
  // launch looked like the app would not open. Ask only once, from the
  // 5th open on, after 30 seconds of real use in that session, and
  // fail silently. The settings rate button stays available any time.
  // Fail-open: a wrong-typed stored value throws on getInt; that must
  // never stop the app from opening.
  var opens = 0;
  var reviewAsked = true;
  try {
    opens = (prefs.getInt('open_count') ?? 0) + 1;
    await prefs.setInt('open_count', opens);
    reviewAsked = prefs.getBool('review_prompt_shown') ?? false;
  } catch (_) {}
  if (opens >= 5 && !reviewAsked) {
    Future.delayed(const Duration(seconds: 30), () async {
      try {
        await prefs.setBool('review_prompt_shown', true);
        final r = InAppReview.instance;
        // Fallback rule: if Google's official review UI does not open,
        // times out, or fails, skip silently and the app carries on.
        // It must never block launch. The manual rate button in
        // settings (opens the store page) is the safe fallback.
        final available = await r
            .isAvailable()
            .timeout(const Duration(seconds: 5), onTimeout: () => false);
        if (available) {
          await r
              .requestReview()
              .timeout(const Duration(seconds: 5), onTimeout: () {});
        }
      } catch (_) {
        // Review prompt is best-effort only.
      }
    });
  }

  // Re-apply the opt-in study reminder (follows time-zone changes). Best effort.
  try {
    await Reminders.refresh(prefs);
  } catch (_) {}

  if (AppConfig.adsEnabled && !kIsWeb) {
    // Ask for consent where required (EEA/UK), then start the ads SDK.
    // Never block app start on it.
    Future<void> startAdsWhenAllowed([int attempt = 0]) async {
      // canRequestAds() reflects the UMP state, so this stays policy-safe:
      // it only starts the SDK when consent is not required or was given.
      // A single false here used to leave the app with no ads for the whole
      // session, so re-check and retry with backoff instead of checking once.
      var allowed = false;
      try {
        allowed = await ConsentInformation.instance.canRequestAds();
      } catch (_) {
        // Treat an SDK error as "not yet": the retry below covers it.
      }
      if (!allowed) {
        if (attempt < 4) {
          await Future<void>.delayed(Duration(seconds: 3 * (attempt + 1)));
          return startAdsWhenAllowed(attempt + 1);
        }
        debugPrint('Ads: consent not granted after ${attempt + 1} checks');
        return;
      }
      if (attempt == 0 && defaultTargetPlatform == TargetPlatform.iOS) {
        // Ask for tracking permission once, before the ads SDK starts. If it is
        // not granted, only non-personalized ads are requested.
        try {
          // Apple expects the ATT prompt after the app is active, not during
          // launch: wait at least 1.2 s before asking.
          await Future<void>.delayed(const Duration(milliseconds: 1200));
          var status =
              await AppTrackingTransparency.trackingAuthorizationStatus;
          if (status == TrackingStatus.notDetermined) {
            status =
                await AppTrackingTransparency.requestTrackingAuthorization();
          }
          AdConfig.nonPersonalized = status != TrackingStatus.authorized;
        } catch (_) {
          AdConfig.nonPersonalized = true;
        }
      }
      try {
        await MobileAds.instance.initialize();
        AdConfig.adsReady.value = true;
        FullScreenAds.start();
      } catch (e) {
        debugPrint('MobileAds init failed: $e');
        if (attempt < 4) {
          await Future<void>.delayed(Duration(seconds: 3 * (attempt + 1)));
          return startAdsWhenAllowed(attempt + 1);
        }
      }
    }

    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        await ConsentForm.loadAndShowConsentFormIfRequired((_) {});
        await startAdsWhenAllowed();
      },
      (_) {
        // Consent-info failure must not silently kill ads: start when allowed.
        startAdsWhenAllowed();
      },
    );
  }

  WidgetsBinding.instance.addObserver(_AdLifecycle());
  // A failing widget must never hand the user a blank grey screen: show the
  // exception and the first frames of the stack instead of Flutter's grey box.
  ErrorWidget.builder = (details) => _BuildErrorCard(details);

  runApp(
    ProviderScope(
      overrides: [prefsProvider.overrideWithValue(prefs)],
      child: const YdsApp(),
    ),
  );
}

/// Shown in place of Flutter's grey box when a build throws.
class _BuildErrorCard extends StatelessWidget {
  const _BuildErrorCard(this.details);
  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    final stack =
        details.stack?.toString().split('\n').take(6).join('\n') ?? '';
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        color: const Color(0xFFFDF3E7),
        alignment: Alignment.topLeft,
        padding: const EdgeInsets.fromLTRB(14, 40, 14, 14),
        child: SingleChildScrollView(
          child: Text(
            'Build error\n\n${details.exceptionAsString()}\n\n$stack',
            style: const TextStyle(
              fontSize: 12,
              height: 1.35,
              color: Color(0xFF7A1F1F),
            ),
          ),
        ),
      ),
    );
  }
}

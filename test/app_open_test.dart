import 'package:flutter_test/flutter_test.dart';
import 'package:yds/core/ads/fullscreen_ads.dart';

/// The app-open decision ekpssprep uses: a real background trip of at least
/// 30 seconds, and never within 60 seconds of another full-screen ad.
void main() {
  final now = DateTime(2026, 12, 9, 16, 0, 0);

  test('no app-open without a background trip', () {
    expect(FullScreenAds.appOpenAllowed(now: now), isFalse);
  });

  test('a quick switch does not earn an app-open ad', () {
    expect(
      FullScreenAds.appOpenAllowed(
        now: now,
        pausedAt: now.subtract(const Duration(seconds: 10)),
      ),
      isFalse,
    );
  });

  test('30 seconds in the background does', () {
    expect(
      FullScreenAds.appOpenAllowed(
        now: now,
        pausedAt: now.subtract(const Duration(seconds: 30)),
      ),
      isTrue,
    );
  });

  test('never right after another full-screen ad', () {
    expect(
      FullScreenAds.appOpenAllowed(
        now: now,
        pausedAt: now.subtract(const Duration(minutes: 5)),
        lastAdClosedAt: now.subtract(const Duration(seconds: 20)),
      ),
      isFalse,
    );
    expect(
      FullScreenAds.appOpenAllowed(
        now: now,
        pausedAt: now.subtract(const Duration(minutes: 5)),
        lastAdClosedAt: now.subtract(const Duration(seconds: 61)),
      ),
      isTrue,
    );
  });
}

import 'package:flutter/foundation.dart';

/// AdMob IDs. The committed code carries only Google's public test IDs.
/// Real banner unit IDs are supplied at build time with
/// `--dart-define=ADMOB_BANNER_ANDROID=...` and `--dart-define=ADMOB_BANNER_IOS=...`.
/// Without them every build shows test ads. Only the Banner format is used.
class AdConfig {
  AdConfig._();

  static const String _definedBannerAndroid = String.fromEnvironment(
    'ADMOB_BANNER_ANDROID',
  );
  static const String _definedBannerIos = String.fromEnvironment(
    'ADMOB_BANNER_IOS',
  );

  /// True on iOS when tracking permission was not granted: request
  /// non-personalized ads only.
  static bool nonPersonalized = true;

  /// Set once the consent flow allows ads and the SDK is initialised.
  static final ValueNotifier<bool> adsReady = ValueNotifier<bool>(false);

  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  static String get bannerUnitId {
    if (_ios) {
      return _definedBannerIos;
    }
    return _definedBannerAndroid;
  }

  // Interstitial, app open and rewarded: real ids from CI secrets via
  // dart-define; debug builds use Google's test units; empty = format off.
  static const String _prodInterAndroid = String.fromEnvironment(
    'ADMOB_INTERSTITIAL_ANDROID',
  );
  static const String _prodInterIos = String.fromEnvironment(
    'ADMOB_INTERSTITIAL_IOS',
  );
  static const String _prodAppopenAndroid = String.fromEnvironment(
    'ADMOB_APPOPEN_ANDROID',
  );
  static const String _prodAppopenIos = String.fromEnvironment(
    'ADMOB_APPOPEN_IOS',
  );
  static const String _prodRewardedAndroid = String.fromEnvironment(
    'ADMOB_REWARDED_ANDROID',
  );
  static const String _prodRewardedIos = String.fromEnvironment(
    'ADMOB_REWARDED_IOS',
  );

  static String get interstitialUnitId {
    if (_ios) {
      return _prodInterIos;
    }
    return _prodInterAndroid;
  }

  static String get appOpenUnitId {
    if (_ios) {
      return _prodAppopenIos;
    }
    return _prodAppopenAndroid;
  }

  static String get rewardedUnitId {
    if (_ios) {
      return _prodRewardedIos;
    }
    return _prodRewardedAndroid;
  }

  static bool get hasInterstitial => interstitialUnitId.isNotEmpty;
  static bool get hasAppOpen => appOpenUnitId.isNotEmpty;
  static bool get hasRewarded => rewardedUnitId.isNotEmpty;

  // Native (quiz page, below the options): real ids from CI secrets via
  // dart-define; debug builds use Google's test units; empty = format off.
  static const String _prodNativeAndroid = String.fromEnvironment(
    'ADMOB_NATIVE_ANDROID',
  );
  static const String _prodNativeIos = String.fromEnvironment(
    'ADMOB_NATIVE_IOS',
  );

  static String get nativeUnitId {
    if (_ios) {
      return _prodNativeIos;
    }
    return _prodNativeAndroid;
  }

  static bool get hasNative => nativeUnitId.isNotEmpty;

  /// True only when a real unit id is configured for this build.
  /// No test id is ever used as a fallback: without a real unit the app
  /// shows no ads at all.
  static bool get isConfigured => bannerUnitId.isNotEmpty;
}

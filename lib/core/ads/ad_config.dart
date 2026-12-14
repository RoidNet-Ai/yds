import 'package:flutter/foundation.dart';

/// AdMob IDs. The committed code carries only Google's public test IDs.
/// Real banner unit IDs are supplied at build time with
/// `--dart-define=ADMOB_BANNER_ANDROID=...` and `--dart-define=ADMOB_BANNER_IOS=...`.
/// Without them every build shows test ads. Only the Banner format is used.
class AdConfig {
  AdConfig._();

  // Google's public test banner unit IDs.
  static const String _testBannerAndroid =
      'ca-app-pub-3940256099942544/6300978111';
  static const String _testBannerIos = 'ca-app-pub-3940256099942544/2934735716';

  static const String _definedBannerAndroid = String.fromEnvironment(
    'ADMOB_BANNER_ANDROID',
  );
  static const String _definedBannerIos = String.fromEnvironment(
    'ADMOB_BANNER_IOS',
  );

  /// True on iOS when tracking permission was not granted: request
  /// non-personalized ads only.
  static bool nonPersonalized = false;

  /// Set once the consent flow allows ads and the SDK is initialised.
  static final ValueNotifier<bool> adsReady = ValueNotifier<bool>(false);

  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  static String get bannerUnitId {
    if (_ios) {
      return _definedBannerIos.isNotEmpty ? _definedBannerIos : _testBannerIos;
    }
    return _definedBannerAndroid.isNotEmpty
        ? _definedBannerAndroid
        : _testBannerAndroid;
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

  static const String _testInterAndroid =
      'ca-app-pub-3940256099942544/1033173712';
  static const String _testInterIos = 'ca-app-pub-3940256099942544/4411468910';
  static const String _testAppopenAndroid =
      'ca-app-pub-3940256099942544/9257395921';
  static const String _testAppopenIos =
      'ca-app-pub-3940256099942544/5575463023';
  static const String _testRewardedAndroid =
      'ca-app-pub-3940256099942544/5224354917';
  static const String _testRewardedIos =
      'ca-app-pub-3940256099942544/1712485313';

  static String get interstitialUnitId {
    if (_ios) {
      return _prodInterIos.isNotEmpty ? _prodInterIos : _testInterIos;
    }
    return _prodInterAndroid.isNotEmpty ? _prodInterAndroid : _testInterAndroid;
  }

  static String get appOpenUnitId {
    if (_ios) {
      return _prodAppopenIos.isNotEmpty ? _prodAppopenIos : _testAppopenIos;
    }
    return _prodAppopenAndroid.isNotEmpty
        ? _prodAppopenAndroid
        : _testAppopenAndroid;
  }

  static String get rewardedUnitId {
    if (_ios) {
      return _prodRewardedIos.isNotEmpty ? _prodRewardedIos : _testRewardedIos;
    }
    return _prodRewardedAndroid.isNotEmpty
        ? _prodRewardedAndroid
        : _testRewardedAndroid;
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

  static const String _testNativeAndroid =
      'ca-app-pub-3940256099942544/2247696110';
  static const String _testNativeIos = 'ca-app-pub-3940256099942544/3986624511';

  static String get nativeUnitId {
    if (_ios) {
      return _prodNativeIos.isNotEmpty ? _prodNativeIos : _testNativeIos;
    }
    return _prodNativeAndroid.isNotEmpty
        ? _prodNativeAndroid
        : _testNativeAndroid;
  }

  static bool get hasNative => nativeUnitId.isNotEmpty;
}

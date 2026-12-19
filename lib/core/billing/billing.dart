import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../state/app_state.dart';

/// RevenueCat public SDK keys are passed at build time, for example
/// `--dart-define=RC_ANDROID_KEY=goog_xxx --dart-define=RC_IOS_KEY=appl_xxx`.
/// The free-tier gate is on by default: it does not wait for RevenueCat to
/// finish configuring, and a configure failure must not silently open the
/// whole bank. Only a real "pro" entitlement opens everything.
/// A screenshot capture build opens the whole app, so the store images show the
/// real lessons, question banks and answered states instead of rows with a lock
/// on them. Only the capture workflow passes this define; a release build never
/// sets it, so shipped users are gated exactly as before.
const bool captureUnlocked =
    bool.fromEnvironment('SHOTS_UNLOCKED') && !kReleaseMode;

class BillingConfig {
  BillingConfig._();

  // This app's own RevenueCat public keys are built in (project
  // projcc0dfba4, read 2026-12-18): a public key is meant to ship inside the
  // app, and an empty --dart-define falls back here instead of blanking it.
  static const String _androidDefine = String.fromEnvironment('RC_ANDROID_KEY');
  static const String _iosDefine = String.fromEnvironment('RC_IOS_KEY');
  static const String _androidBuiltIn = 'goog_vXDErDVwQnQBfGvEQawIeqcKsBB';
  static const String _iosBuiltIn = 'appl_RFHzdZJUXxLvcKjFGOOuyJMYAwz';
  static const String androidKey = _androidDefine == ''
      ? _androidBuiltIn
      : _androidDefine;
  static const String iosKey = _iosDefine == '' ? _iosBuiltIn : _iosDefine;

  /// Entitlement identifier configured in RevenueCat.
  static const String entitlement = 'pro';

  /// Offering identifier of the one-time welcome offer (optional).
  static const String welcomeOffering = 'welcome';

  static String get apiKey {
    if (kIsWeb) return '';
    return defaultTargetPlatform == TargetPlatform.iOS ? iosKey : androidKey;
  }

  /// Store product ids follow com.roidnet.yds.`<product>`. Matching is done
  /// with "contains" because Google appends the base plan to subscription ids.
  static const String weekly = 'pro_weekly';
  static const String monthly = 'pro_monthly';
  static const String yearly = 'pro_yearly';
  static const String lifetime = 'pro_lifetime';
}

class BillingState {
  const BillingState({
    this.configured = false,
    this.pro = false,
    this.current,
    this.welcome,
    this.loading = false,
    this.error,
  });

  final bool configured;
  final bool pro;
  final Offering? current;
  final Offering? welcome;
  final bool loading;
  final String? error;

  /// True when free-tier limits and paywalls apply. On by default (see the
  /// file header): [configured] only says the store answered, it must not
  /// decide whether paid content is locked.
  bool get gating => !captureUnlocked && !pro;

  BillingState copyWith({
    bool? configured,
    bool? pro,
    Offering? current,
    Offering? welcome,
    bool? loading,
    String? error,
    bool clearError = false,
  }) => BillingState(
    configured: configured ?? this.configured,
    pro: pro ?? this.pro,
    current: current ?? this.current,
    welcome: welcome ?? this.welcome,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
  );
}

class BillingNotifier extends Notifier<BillingState> {
  static const _proKey = 'pro_cached';

  @override
  BillingState build() {
    final prefs = ref.watch(prefsProvider);
    Future.microtask(_init);
    return BillingState(pro: prefs.getBool(_proKey) ?? false);
  }

  bool _initializing = false;

  Future<void> _init() async {
    if (_initializing) return;
    // No store in widget tests: configuring there only leaves pending
    // timeout timers behind. Gating stays on by default.
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) return;
    final key = BillingConfig.apiKey;
    if (key.isEmpty) {
      state = state.copyWith(error: 'init');
      return;
    }
    _initializing = true;
    try {
      // Timeouts: a hung store/RevenueCat call must never leave the paywall
      // spinning forever or block anything else. Failure keeps the free
      // tier open and paid content locked (gating is on by default).
      await Purchases.configure(PurchasesConfiguration(key))
          .timeout(const Duration(seconds: 20));
      state = state.copyWith(configured: true, clearError: true);
      Purchases.addCustomerInfoUpdateListener(_apply);
      _apply(
        await Purchases.getCustomerInfo().timeout(const Duration(seconds: 20)),
      );
      await refreshOfferings();
    } catch (_) {
      state = state.copyWith(error: 'init');
    } finally {
      _initializing = false;
    }
  }

  /// Subscriptions and lifetime are decided by the "pro" entitlement, which
  /// RevenueCat expires for auto-renewing subscriptions.
  void _apply(CustomerInfo info) {
    final pro = info.entitlements.active.containsKey(BillingConfig.entitlement);
    ref.read(prefsProvider).setBool(_proKey, pro);
    state = state.copyWith(pro: pro);
  }

  Future<void> refreshOfferings() async {
    // The paywall Retry button lands here. If init never succeeded (empty
    // key in an old build, store timeout), retrying must re-run init, not
    // return silently and leave "plans unavailable" forever.
    if (!state.configured) {
      state = state.copyWith(loading: true, clearError: true);
      await _init();
      if (!state.configured) {
        state = state.copyWith(loading: false, error: 'offerings');
      }
      return;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      final offerings = await Purchases.getOfferings().timeout(
        const Duration(seconds: 20),
      );
      state = state.copyWith(
        current: offerings.current,
        welcome: offerings.all[BillingConfig.welcomeOffering],
        loading: false,
      );
    } catch (_) {
      state = state.copyWith(loading: false, error: 'offerings');
    }
  }

  /// Returns true when the purchase unlocked pro.
  Future<bool> buy(Package package) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final result = await Purchases.purchase(PurchaseParams.package(package));
      _apply(result.customerInfo);
      state = state.copyWith(loading: false);
      return state.pro;
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      state = state.copyWith(
        loading: false,
        error: code == PurchasesErrorCode.purchaseCancelledError
            ? null
            : 'purchase',
      );
      return false;
    }
  }

  Future<bool> restore() async {
    if (!state.configured) return false;
    state = state.copyWith(loading: true, clearError: true);
    try {
      _apply(await Purchases.restorePurchases());
      state = state.copyWith(loading: false);
      return state.pro;
    } on PlatformException {
      state = state.copyWith(loading: false, error: 'restore');
      return false;
    }
  }
}

final billingProvider = NotifierProvider<BillingNotifier, BillingState>(
  BillingNotifier.new,
);

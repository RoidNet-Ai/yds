import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../billing/billing.dart';
import '../l10n/strings.dart';
import 'ad_config.dart';

/// Quiz-area native ad, placed below the answer options: clearly labeled,
/// fixed height so it never shifts the options, hidden for Pro.
class NativeAdCard extends ConsumerStatefulWidget {
  const NativeAdCard({super.key});

  @override
  ConsumerState<NativeAdCard> createState() => _NativeAdCardState();
}

class _NativeAdCardState extends ConsumerState<NativeAdCard> {
  NativeAd? _ad;
  bool _loaded = false;

  static final bool _isTest =
      kIsWeb || Platform.environment.containsKey('FLUTTER_TEST');

  @override
  void initState() {
    super.initState();
    if (_isTest || !AdConfig.hasNative) return;
    if (AdConfig.adsReady.value) {
      _loadAd();
    } else {
      // SDK not initialized yet (consent/init still running): wait for it.
      AdConfig.adsReady.addListener(_onReady);
    }
  }

  void _onReady() {
    if (AdConfig.adsReady.value) {
      AdConfig.adsReady.removeListener(_onReady);
      if (mounted && _ad == null) _loadAd();
    }
  }

  void _loadAd() {
    _ad = NativeAd(
      adUnitId: AdConfig.nativeUnitId,
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          _ad = null;
        },
      ),
      request: const AdRequest(nonPersonalizedAds: true),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.small,
      ),
    )..load();
  }

  @override
  void dispose() {
    AdConfig.adsReady.removeListener(_onReady);
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(billingProvider).pro) return const SizedBox.shrink();
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('adLabel'),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(height: 100, child: AdWidget(ad: ad)),
        ],
      ),
    );
  }
}

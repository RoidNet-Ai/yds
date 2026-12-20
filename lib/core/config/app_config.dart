import '../ads/ad_config.dart';

/// Central app configuration. All app-wide values flow through here;
/// nothing is hardcoded in widgets.
class AppConfig {
  AppConfig._();

  // Identity
  static const String packageName = 'com.roidnet.yds';
  static const String packageSuffix = 'yds';
  static const String appName = 'YDS Kelime ve Dil Bilgisi';
  static const String storeTitle = 'YDS Kelime: YÖKDİL Vocabulary Prep';
  static const String developerName = 'RoidNet';

  /// App Store Connect app id (com.roidnet.yds), for the rate/share links.
  static const String appStoreId = '6844229083';
  static const String appStoreUrl =
      'https://apps.apple.com/app/id$appStoreId?utm_source=$packageSuffix';

  // Monetization: AdMob banner on Home and Practice. IAP stays off until
  // the owner's RevenueCat keys are passed at build time.
  /// Free tier: full mock exams per day. Applies only when billing is
  /// configured (RevenueCat keys passed at build time).
  static const int freeMocksPerDay = 1;

  /// Practice answers a free user can check per day. Pro is unlimited.
  static const int freePracticePerDay = 25;
  static bool get adsEnabled => AdConfig.isConfigured;
  static const bool iapEnabled =
      true; // billing is live: BillingConfig reads RC_IOS_KEY at build time

  // Links (all external links carry UTM tracking).
  static const String website =
      'https://roidnet.com/?utm_source=$packageSuffix';
  static const String whatsapp =
      'https://wa.me/963933025098?utm_source=$packageSuffix';
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=$packageName&utm_source=$packageSuffix';
  static const String bknUrl = 'https://www.osym.gov.tr';

  // YDS/YÖKDİL: 80 questions in 180 min (135 sec/question). Verify current
  // format at osym.gov.tr.
  static const double passScore = 0.60;
  static const int examTimePerQuestionSec =
      90; // YDS pace is 135 s/q; 90 keeps mocks brisk

  // Daily goal options (questions/day)
  /// YDS class steps the app supports (A1 beginner to C1 advanced).
  static const List<String> classCodes = ['A', 'B', 'C'];

  static const List<int> dailyGoalOptions = [10, 20, 30];
  static const int defaultDailyGoal = 20;

  // Standard RoidNet settings/contact config (skills: roidnet-standards)
  static const bool isReligiousApp = false;
  static const String feedbackCollection = 'feedback';
  static String get privacyPolicyUrl =>
      'https://roidnet.com/links/app-privacy.html?utm_source=$packageSuffix';
  static String get termsOfUseUrl =>
      'https://roidnet.com/links/app-terms.html?utm_source=$packageSuffix';
  static String get iqraUrl =>
      'https://roidnet.com/links/iqra.html?utm_source=$packageSuffix';
  static String get ourAppsUrl =>
      'https://roidnet.com/links/apps.html?utm_source=$packageSuffix';
  static String get whatsappChannelUrl =>
      'https://roidnet.com/l/wa-channel/?utm_source=$packageSuffix';
  static const String roidnetUrl = 'https://roidnet.com/';
  static const String supportEmail = 'info@roidnet.com';
  static const String whatsappNumber = '+963933025098';
  static const String contactPhone = '+963 933 025 098';
  static String getWhatsappUrl(String languageCode) {
    final isArabic = languageCode == 'ar';
    final waName = appName;
    final message = isArabic
        ? 'السلام عليكم، أتواصل معكم من تطبيق ($waName) وأرغب في الاستفسار عن خدمات تطوير التطبيقات المخصصة.'
        : 'Hello, I am coming from ($waName) app and I want to inquire about custom app development services.';
    return 'https://wa.me/${whatsappNumber.replaceAll('+', '').replaceAll(' ', '')}?text=${Uri.encodeComponent(message)}';
  }
}

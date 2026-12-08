/// Central app configuration. All app-wide values flow through here;
/// nothing is hardcoded in widgets.
class AppConfig {
  AppConfig._();

  // Identity
  static const String packageName = 'com.roidnet.yds';
  static const String packageSuffix = 'yds';
  static const String appName = 'YDS Kelime';
  static const String storeTitle = 'YDS Kelime: YÖKDİL Vocabulary Prep';
  static const String developerName = 'RoidNet';

  // Monetization: AdMob banner on Home and Practice. IAP stays off until
  // the owner's RevenueCat keys are passed at build time.
  /// Free tier: full mock exams per day. Applies only when billing is
  /// configured (RevenueCat keys passed at build time).
  static const int freeMocksPerDay = 1;

  /// Practice answers a free user can check per day. Pro is unlimited.
  static const int freePracticePerDay = 25;
  static const bool adsEnabled =
      true; // banner only; IDs in core/ads/ad_config.dart
  static const bool iapEnabled = false;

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
  static const List<int> dailyGoalOptions = [10, 20, 30];
  static const int defaultDailyGoal = 20;
}

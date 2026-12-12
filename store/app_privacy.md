# App Privacy (App Store Connect) + Data Safety answers

Decision record 2026-12-12. Source of truth in code: Google AdMob (free
tier, ATT-gated), RevenueCat (purchases, anonymous id), on-device progress
(shared_preferences). No account, no analytics/crash SDK of our own.
Matches ios/Runner/PrivacyInfo.xcprivacy (NSPrivacyTracking=true).

## App Store Connect "App Privacy" (declare exactly this)
Data not linked to identity:
- Device ID — Third-Party Advertising, Analytics; used for tracking (AdMob, ATT-gated)
- Product Interaction — Third-Party Advertising, Analytics; used for tracking (AdMob)
- Coarse Location — Third-Party Advertising, Analytics; used for tracking (IP-derived, AdMob)
- Purchase History — App Functionality (RevenueCat)
- User ID — App Functionality (RevenueCat anonymous id)
Apple exposes no public API for the App Privacy label; entering/publishing
these answers is an App Store Connect dashboard step before submission.

## Google Play Data Safety
store/data_safety.csv is the import file (collects data, encrypted in
transit, no account creation; User IDs, Purchase history, Approximate
location, plus AdMob device/other IDs, diagnostics and app interactions).
Play Console state was verified closed 2026-12-12 (Advertising ID done,
Need attention empty, 18+, Data Safety consistent with AdMob).

## Privacy policy / terms
- https://roidnet.com/links/app-privacy.html?utm_source=yds
- https://roidnet.com/links/app-terms.html?utm_source=yds
Shared generic page; an app-specific section naming AdMob advertising ID
and RevenueCat anonymous id/purchase history is advised before submission.

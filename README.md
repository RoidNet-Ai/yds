# YDS Kelime (com.roidnet.yds)

YDS/YÖKDİL/YDT vocabulary + grammar prep: 560 original questions (13 vocabulary sets = 520, grammar = 40) plus a 24-entry glossary; every explanation carries the Turkish meaning of the correct answer.

- Engine: quiz engine shared across RoidNet exam-prep apps (Flutter 3.50).
- Content: `tools/content_*.py` -> `tools/build_bank.py` -> `assets/questions/*.json`. Original sentences only, no copied past-exam text.
- Locales: tr (primary) + en + ar UI; questions in English, like the real exam.
- Store parity: icons (flutter_launcher_icons), golden screenshots (`STORE_SHOTS=1 flutter test test/screenshot_test.dart --update-goldens`), fastlane metadata (android tr-TR/en-US/ar, ios tr/en-US/ar-SA in fastlane/metadata/ios), AdMob + RevenueCat keyless placeholders (pro_weekly/monthly/yearly/lifetime).
- Gates: `flutter analyze` (0 issues), `flutter test` (green).
- Not an official ÖSYM app; verify exam format at osym.gov.tr.

## RevenueCat keys
Public RevenueCat SDK keys (not secrets) are in `revenuecat.dart_defines.json`. Build with `flutter build ... --dart-define-from-file=revenuecat.dart_defines.json`; the code reads `RC_IOS_KEY` / `RC_ANDROID_KEY` via `String.fromEnvironment`. For CI, pass the same two values as dart-defines.

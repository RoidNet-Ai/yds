#!/usr/bin/env bash
# Prints the language codes the app itself declares, one line, space separated.
# The capture job reads this instead of keeping its own list: a second list
# drifts the moment a language is added, and then the job renders one language
# and files it under the name of another.
set -uo pipefail
cd "$(dirname "$0")/.."

codes=""
if [ -f lib/core/i18n/tr.dart ]; then
  codes=$(sed -n '/static const ui/,/];/p' lib/core/i18n/tr.dart | grep -o "('[a-z-]*'," | tr -d "('," | tr '\n' ' ' | sed 's/ *$//' || true)
fi
if [ -z "$codes" ] && [ -f lib/core/l10n/strings.dart ]; then
  codes=$(grep -o "^enum AppLang *{[^}]*}" lib/core/l10n/strings.dart | sed 's/.*{//;s/}.*//;s/,//g' | tr '\n' ' ' | sed 's/ *$//' || true)
fi
if [ -z "$codes" ] && [ -f lib/core/l10n/strings.dart ]; then
  codes=$(grep -m1 -A3 "supportedLangCodes *= *\[" lib/core/l10n/strings.dart | tr '\n' ' ' | sed 's/.*\[//;s/\].*//' | grep -o "'[a-z-]*'" | tr -d "'" | tr '\n' ' ' | sed 's/ *$//' || true)
fi
if [ -z "$codes" ] && [ -f lib/app.dart ]; then
  codes=$(grep -m1 -A6 "kAppLocales *=" lib/app.dart | tr '\n' ' ' | sed 's/.*\[//;s/\].*//' | grep -o "Locale('[a-z-]*')" | sed "s/Locale('//;s/')//" | tr '\n' ' ' | sed 's/ *$//' || true)
fi
if [ -z "$codes" ] && [ -f lib/app.dart ]; then
  codes=$(grep -m1 "supportedLocales:" lib/app.dart | grep -o "Locale('[a-z-]*')" | sed "s/Locale('//;s/')//" | tr '\n' ' ' | sed 's/ *$//' || true)
fi
if [ -z "$codes" ]; then
  for f in lib/l10n/app_localizations.dart lib/l10n/gen/app_localizations.dart; do
    [ -f "$f" ] || continue
    codes=$(grep -m1 -A6 "supportedLocales *=" "$f" | tr '\n' ' ' | grep -o "Locale('[a-z-]*')" | sed "s/Locale('//;s/')//" | tr '\n' ' ' | sed 's/ *$//' || true)
    [ -n "$codes" ] && break
  done
fi
if [ -z "$codes" ]; then
  echo "app_langs: could not find the app's language list" >&2
  exit 1
fi
echo "$codes"

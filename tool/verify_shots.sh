#!/bin/bash
# Checks that a screenshot capture run produced a usable, distinct, translated set.
#
#   1. at least MIN_SHOTS png files                  (a silent no-op run must fail)
#   2. at least MIN_DISTINCT different images        (a stuck screen must fail)
#   3. a manifest of the screens the walker visited, with at least MIN_SCREENS
#      distinct screen ids                            (six states of one screen must fail)
#   4. a non-English pass must differ from the English baseline on a coarse
#      16x16 hash, and must actually compare something (0 comparisons fail)
#
# Usage: verify_shots.sh <shot dir> <lang> [baseline file]
# An English run writes the baseline to the path given (default tool/shot_baseline_en.txt)
# and the workflow uploads it, so it can be committed.
set -u
DIR=${1:?shot dir}
LANG_CODE=${2:-en}
BASELINE=${3:-tool/shot_baseline_en.txt}
MIN_SHOTS=${MIN_SHOTS:-5}
MIN_DISTINCT=${MIN_DISTINCT:-6}
MIN_SCREENS=${MIN_SCREENS:-6}

if [ ! -d "$DIR" ]; then
  echo "::error::no capture directory at $DIR"
  exit 1
fi

mapfile -t FILES < <(find "$DIR" -name '*.png' | sort)
N=${#FILES[@]}
echo "captured $N screenshots in $DIR"
if [ "$N" -lt "$MIN_SHOTS" ]; then
  echo "::error::capture produced $N screenshots; at least $MIN_SHOTS are required"
  exit 1
fi

# Distinctness on the full image.
DISTINCT=$(for f in "${FILES[@]}"; do shasum -a 256 "$f" | cut -d' ' -f1; done | sort -u | wc -l | tr -d ' ')
echo "distinct images: $DISTINCT of $N"
if [ "$DISTINCT" -lt "$MIN_DISTINCT" ]; then
  echo "::error::only $DISTINCT distinct images; the walker is stuck on one screen"
  exit 1
fi

# The manifest the walker writes next to the shots: "<file> <screen id>".
MANIFEST=$(find "$DIR" -name 'manifest.txt' | sort | head -1)
if [ -z "$MANIFEST" ]; then
  echo "::error::no manifest.txt in the capture; the walker must record which screen each shot is"
  exit 1
fi
SCREENS=$(awk '{print $2}' "$MANIFEST" | grep -v '^$' | sort -u | wc -l | tr -d ' ')
echo "distinct screens in the manifest: $SCREENS"
if [ "$SCREENS" -lt "$MIN_SCREENS" ]; then
  echo "::error::the walker recorded $SCREENS distinct screens; at least $MIN_SCREENS are required"
  exit 1
fi
# The screen ids must be the ones this app expects, so an invented id fails.
VOCAB=${SCREENS_FILE:-tool/shots_screens.txt}
if [ ! -f "$VOCAB" ]; then
  echo "::error::no $VOCAB; the expected screens of this capture must be listed"
  exit 1
fi
UNKNOWN=$(awk '{print $2}' "$MANIFEST" | grep -v '^$' | cut -d'#' -f1 | sort -u \
  | comm -23 - <(grep -v '^#' "$VOCAB" | grep -c . >/dev/null; grep -v '^#' "$VOCAB" | sed '/^$/d' | sort -u))
if [ -n "$UNKNOWN" ]; then
  echo "::error::the manifest names screens this app does not capture: $(echo "$UNKNOWN" | tr '\n' ' ')"
  exit 1
fi
echo "manifest screens all appear in $VOCAB"

# Coarse hash per image: 16x16, so layout matters and pixels do not.
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
: > "$TMP/coarse.txt"
SKIPPED=0
for f in "${FILES[@]}"; do
  if ! sips -z 16 16 "$f" --out "$TMP/c.png" >/dev/null 2>&1; then
    SKIPPED=$((SKIPPED+1))
    continue
  fi
  shasum -a 256 "$TMP/c.png" | cut -d' ' -f1 >> "$TMP/coarse.txt"
done
COMPARED=$(sort -u "$TMP/coarse.txt" | wc -l | tr -d ' ')
echo "coarse hashes: $COMPARED (skipped $SKIPPED files that could not be downscaled)"
if [ "$COMPARED" -eq 0 ]; then
  echo "::error::no frame could be downscaled, so nothing was compared"
  exit 1
fi

if [ "$LANG_CODE" = "en" ]; then
  {
    echo "# Coarse 16x16 hashes of the English capture frames."
    echo "# Written by tool/verify_shots.sh; commit this file so a non-English pass can be checked."
    sort -u "$TMP/coarse.txt"
  } > "$BASELINE"
  echo "wrote $BASELINE with $COMPARED hashes"
  cat "$BASELINE"
  exit 0
fi

if [ ! -f "$BASELINE" ]; then
  echo "::error::no English baseline at $BASELINE; run an English capture and commit the file it writes before trusting a non-English pass"
  exit 1
fi
HASHES=$(grep -v '^#' "$BASELINE" | grep -c . || true)
if [ "$HASHES" -eq 0 ]; then
  echo "::error::$BASELINE holds no hashes; the comparison would compare nothing"
  exit 1
fi
if [ "$HASHES" -lt "$MIN_DISTINCT" ]; then
  echo "::error::$BASELINE holds $HASHES hashes, fewer than the $MIN_DISTINCT a real English run produces"
  exit 1
fi
TOTAL=$(sort -u "$TMP/coarse.txt" | wc -l | tr -d ' ')
if [ "$TOTAL" -eq 0 ]; then
  echo "::error::nothing was compared"
  exit 1
fi
if [ "$HASHES" -lt "$TOTAL" ]; then
  echo "::error::$BASELINE holds $HASHES hashes but this pass produced $TOTAL frames; a short baseline cannot prove anything"
  exit 1
fi
# Inverted test: a translated pass must NOT repeat the English frames. One
# match is tolerated (a splash or a language-neutral chart), more is not.
SAME=$(comm -12 <(sort -u "$TMP/coarse.txt") <(grep -v '^#' "$BASELINE" | sort -u) | wc -l | tr -d ' ')
echo "$LANG_CODE pass: $SAME of $TOTAL frames appear in the $HASHES English hashes (tolerance 1)"
if [ "$SAME" -gt 1 ]; then
  echo "::error::$SAME of $TOTAL $LANG_CODE frames are identical to the English ones; the language switch did not take effect"
  exit 1
fi

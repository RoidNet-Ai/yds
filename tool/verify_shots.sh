#!/bin/bash
# Checks a screenshot capture run actually produced a usable, distinct set.
#
#   1. at least MIN_SHOTS png files            (a silent no-op run must fail)
#   2. at least MIN_DISTINCT different images  (a stuck screen must fail)
#   3. an Arabic pass that repeats the English frames must fail, compared on a
#      coarse 16x16 hash so antialiasing and status-bar clocks do not matter
#
# Usage: verify_shots.sh <shot dir> <lang> [baseline file]
# The baseline is a file of coarse hashes, one per line, from an English run
# (the workflow writes it as an artifact so it can be committed once).
set -u
DIR=${1:?shot dir}
LANG_CODE=${2:-en}
BASELINE=${3:-}
MIN_SHOTS=${MIN_SHOTS:-5}
MIN_DISTINCT=${MIN_DISTINCT:-6}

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

# Coarse hash per image: 16x16 greyscale, so layout matters and pixels do not.
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
: > "$TMP/coarse.txt"
for f in "${FILES[@]}"; do
  if ! sips -z 16 16 "$f" --out "$TMP/c.png" >/dev/null 2>&1; then
    echo "::warning::could not downscale $f; skipping its coarse hash"
    continue
  fi
  shasum -a 256 "$TMP/c.png" | cut -d' ' -f1 >> "$TMP/coarse.txt"
done

if [ "$LANG_CODE" = "en" ]; then
  echo "English baseline hashes (commit as tool/shot_baseline_en.txt if it changed):"
  sort -u "$TMP/coarse.txt"
  exit 0
fi

if [ -z "$BASELINE" ] || [ ! -f "$BASELINE" ]; then
  echo "::error::no English baseline at ${BASELINE:-<unset>}; run an English capture, take the hashes it prints, and commit them as tool/shot_baseline_en.txt before trusting a non-English pass"
  exit 1
fi

SAME=$(comm -12 <(sort -u "$TMP/coarse.txt") <(sort -u "$BASELINE") | wc -l | tr -d ' ')
TOTAL=$(sort -u "$TMP/coarse.txt" | wc -l | tr -d ' ')
echo "$LANG_CODE pass: $SAME of $TOTAL frames match the English set"
if [ "$TOTAL" -gt 0 ] && [ "$SAME" -ge "$TOTAL" ]; then
  echo "::error::the $LANG_CODE pass produced the same frames as English; the language switch did not take effect"
  exit 1
fi

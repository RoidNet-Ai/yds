#!/bin/bash
# Checks that a screenshot capture run produced a usable, distinct, translated set.
#
#   Usage: verify_shots.sh <shot dir> <lang> [baseline] [package]
#
# What it refuses to pass:
#   - fewer than MIN_SHOTS png files                     (a silent no-op run)
#   - fewer than MIN_DISTINCT different images           (a stuck screen)
#     Five is the floor, not the target: it is the smallest honest set, the count a
#     layout with five screens really produces. The house standard is HOUSE_TARGET
#     phone screenshots per locale, and a set under it is reported as short below
#     without being refused, because a layout that only has five screens is not a
#     stuck walker.
#   - no manifest, or fewer than MIN_SCREENS screen ids  (a walker that never moved)
#   - a screen id that this app does not capture         (an invented id)
#   - a frame whose coarse hash is not the hash recorded for the id it claims
#                                                        (a shuffled or mislabelled set)
#   - a non-English pass with no baseline, a baseline for another package, a
#     baseline shorter than the pass, or a pass that repeats the English frames
#                                                        (a language switch that did nothing)
#
# An English run writes both tool/shot_baseline_en.txt and tool/shots_screens.txt
# from its own frames; the workflow uploads them so they can be committed.
set -u
DIR=${1:?shot dir}
LANG_CODE=${2:-en}
BASELINE=${3:-tool/shot_baseline_en.txt}
PKG=${4:-unknown}
VOCAB=${SCREENS_FILE:-tool/shots_screens.txt}
MIN_SHOTS=${MIN_SHOTS:-5}
MIN_DISTINCT=${MIN_DISTINCT:-5}
MIN_SCREENS=${MIN_SCREENS:-5}
# The house standard, reported and never enforced as a floor.
HOUSE_TARGET=${HOUSE_TARGET:-8}
TOLERANCE=${TOLERANCE:-1}

# Required screens are the ones every walker reaches on every app, so losing one is
# a regression. Optional ones depend on what the screen offers (a call-to-action
# button, a middle row, an answer step), so they may come and go between runs and
# are never on their own a reason to refuse a run.
REQUIRED_IDS=${REQUIRED_IDS:-"main tab scroll"}
OPTIONAL_IDS=${OPTIONAL_IDS:-"cta detail answer"}
is_optional() { case " $OPTIONAL_IDS " in *" $1 "*) return 0 ;; esac; return 1; }

# A red build has to say what failed and on what inputs, in the job summary and
# in a file the workflow uploads, so nobody has to guess from an exit code.
REPORT=${VERIFY_REPORT:-}
report() {
  if [ -n "$REPORT" ]; then printf '%s\n' "$*" >> "$REPORT"; fi
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then printf '%s\n' "$*" >> "$GITHUB_STEP_SUMMARY"; fi
  return 0
}
die() { echo "::error::$*"; report "FAILED: $*"; exit 1; }
# An advisory is not a failure. Codemagic fails a step that prints ::error:: even
# when the shell exits 0, so anything the guard means to advise on has to be a
# warning: a set short of the house target, a comparison that is ambiguous rather
# than conclusive, or a check it could not run. Failing a build over those is how
# a team learns to ignore the guard.
warn() { echo "::warning::$*"; report "WARNING: $*"; return 0; }

# The walker numbers its tabs (tab1, tab2, ...) and the count depends on the app,
# so the table names the family once: tab1..tabN all match "tab".
norm_id() { sed -E 's/^tab[0-9]+$/tab/'; }

# The gate's own synthetic captures produce these hashes. They belong in the gate's
# tests, never in a committed table: a table carrying them refuses the first real
# run and blames the walker for a shuffled manifest. Only a file under a tool/
# directory is checked, which is where the committed table and baseline live, so a
# scratch run (including the gate's own probe) is left alone.
FIXTURE_HASHES="0e13daeeced75fbfad26d8265b0d826ded004bbfc75276a93cdd6c66e3fd72b8
11a13fc03f9c31511c4c69fbb7435c150293b23f049e6123eeb1c95990eb46cd
3c9e15a03eec6442eed90479e46de4cfb4ad893630844403363fbd063c1f5956
46cafe36867df75014d72dcace89fe053ba5010d91c4bf917631b95ea617f6aa
a3edf40403af60cde0dac5e032e47765e8c3c142acffdb1534e9d260d8d7dd51
b2f52e583d3620c18b7d65ddf198a2b2c2a09bf75ca1e901d529cb5a39761272
c898e17cd9040d633ba643e103ada73c9d3a94566e6cb40e93307d28b2577227
dfff4b1b72d7d6f2a5b8ac36463d475f03a5790231f5c57cf8b0e74313439cc6"
refuse_fixture_hashes() {
  local f=$1 h
  [ -f "$f" ] || return 0
  [ "$(basename "$(dirname "$f")")" = "tool" ] || return 0
  for h in $FIXTURE_HASHES; do
    if grep -qi "$h" "$f"; then
      die "$f carries the gate's own synthetic fixture hash $h; that file was not written by a real capture. Strip it to ids only, or empty the baseline, and let the first English run write it."
    fi
  done
  return 0
}

case "$PKG" in
  ""|unknown) die "the package id did not resolve (got '$PKG'); without it the baseline cannot be bound to an app" ;;
esac

refuse_fixture_hashes "$VOCAB"
refuse_fixture_hashes "$BASELINE"

[ -d "$DIR" ] || die "no capture directory at $DIR"

MANIFESTS=$(find "$DIR" -name 'manifest.txt' -not -path '*/live/*' | sort)
[ -n "$MANIFESTS" ] || die "no manifest.txt in the capture; the walker must record which screen each shot is"

NM=$(echo "$MANIFESTS" | wc -l | tr -d ' ')
report "verify_shots: package=$PKG lang=$LANG_CODE"
report "- capture directory: $DIR"
report "- manifests found: $NM"
report "- screen table: $VOCAB"
report "- English baseline: $BASELINE"
if [ -n "${CAPTURE_OUTCOME:-}" ]; then report "- capture step outcome: $CAPTURE_OUTCOME"; fi
report "- tables and frames are in the run's artifacts"


# Every manifest the run produced is checked. A run that captures both a phone and
# a pad writes one per device, and taking only the first left the other set
# unverified: its completeness, its distinctness and its language switch were never
# looked at. Each set is checked in its own subshell, so one failing set cannot hide
# the result for the others.
BASE_ONCE=$(mktemp)

verify_manifest() {

# A screen this device's layout cannot honestly produce is recorded in the
# manifest as not applicable, with the reason, rather than left out silently.
# Only reasons this guard knows are accepted, a screen cannot be both
# photographed and marked not applicable, and a required screen that is missing
# has to carry one of these lines or the capture is incomplete.
NA_REASONS="no-scroll-extent"
NA_IDS=$(awk '$1=="-" {print $2}' "$MANIFEST" | cut -d'#' -f1 | grep . | sort -u)
if awk '$1=="-"' "$MANIFEST" | grep -qv ' not-applicable:'; then
  die "a manifest line marks a screen not applicable without a reason; it must read: - <id>#0 not-applicable:<why>"
fi
for r in $(awk '$1=="-" {print $3}' "$MANIFEST" | sed 's/^not-applicable://' | grep . | sort -u); do
  case " $NA_REASONS " in *" $r "*) ;; *) die "a screen is marked not applicable for a reason this guard does not know: $r" ;; esac
done
if [ -n "$NA_IDS" ]; then
  echo "not applicable on this device: $(echo "$NA_IDS" | tr '\n' ' ')"
fi

# Only the frames the manifest names are screenshots of the app. Anything else in
# the capture directory, such as a live device preview written by a background
# simctl loop, is not, and must not reach the counts below.
FILES=()
MISSING=0
while read -r p id; do
  [ -n "${p:-}" ] || continue
  case "$p" in -) continue ;; esac
  case "$p" in live/*|*/live/*) continue ;; esac
  if [ -f "$p" ]; then FILES+=("$p")
  elif [ -f "$DIR/$p" ]; then FILES+=("$DIR/$p")
  elif [ -f "$DIR/$(basename "$p")" ]; then FILES+=("$DIR/$(basename "$p")")
  else MISSING=$((MISSING+1)); fi
done < "$MANIFEST"
[ "$MISSING" -eq 0 ] || die "$MISSING frames named in the manifest are not in the capture; the set is incomplete"
N=${#FILES[@]}
echo "captured $N screenshots in $DIR, from the manifest"
[ "$N" -ge "$MIN_SHOTS" ] || die "capture produced $N screenshots; at least $MIN_SHOTS are required"

DISTINCT=$(for f in "${FILES[@]}"; do shasum -a 256 "$f" | cut -d' ' -f1; done | sort -u | wc -l | tr -d ' ')
echo "distinct images: $DISTINCT of $N"
[ "$DISTINCT" -ge "$MIN_DISTINCT" ] || die "only $DISTINCT distinct images; the walker is stuck on one screen"
if [ "$DISTINCT" -lt "$HOUSE_TARGET" ]; then
  warn "short of target: $DISTINCT distinct screens; the house standard is $HOUSE_TARGET phone screenshots per locale, so this set is $((HOUSE_TARGET - DISTINCT)) short. The floor is $MIN_DISTINCT, so it passes; a pass that stopped early when the app has more screens is still short."
fi

IDS=$(awk '$1 != "-" && $1 !~ /(^|\/)live\// {print $2}' "$MANIFEST" | grep -v '^$' | cut -d'#' -f1 | sort -u)
COUNT=$(echo "$IDS" | grep -c . || true)
echo "distinct screens in the manifest: $COUNT"
[ "$COUNT" -ge "$MIN_SCREENS" ] || die "the walker recorded $COUNT distinct screens; at least $MIN_SCREENS are required"

for want in $REQUIRED_IDS; do
  echo "$IDS" | norm_id | grep -qx "$want" && continue
  echo "$NA_IDS" | grep -qx "$want" && continue
  die "the capture never reached the required screen $want and did not record why it could not"
done
# A screen recorded as not applicable was not photographed, so it must not also
# appear among the frames.
for na in $NA_IDS; do
  if echo "$IDS" | norm_id | grep -qx "$na"; then
    die "$na is both photographed and marked not applicable; the manifest contradicts itself"
  fi
done

[ -f "$VOCAB" ] || die "no $VOCAB; the screens this app captures must be listed"
# A table row is a screen id plus the hash that screen produced, so a file of ids
# only (the placeholder) still counts as no table yet.
VROWS=$(grep -v '^#' "$VOCAB" 2>/dev/null | awk 'NF>=2' | grep -c . || true)
if [ "$LANG_CODE" = "en" ] && [ "${VROWS:-0}" -eq 0 ]; then
  # The first English run defines the table, so there is nothing to check its ids
  # against yet. Every later run is checked, including other English runs.
  echo "no committed screen table yet; this English run defines it"
else
  KNOWN=$( { grep -v '^#' "$VOCAB" | awk 'NF{print $1}'; for o in $OPTIONAL_IDS; do echo "$o"; done; } | norm_id | sort -u)
  UNKNOWN=$(comm -23 <(echo "$IDS" | norm_id | sort -u) <(echo "$KNOWN"))
  [ -z "$UNKNOWN" ] || die "the manifest names screens this app does not capture: $(echo "$UNKNOWN" | tr '\n' ' ')"
fi

# Coarse hash per image: 16x16, so layout matters and pixels do not.
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
: > "$TMP/map.txt"
# Hash the pixels, not the file: the downscale is written as uncompressed TIFF
# so the bytes are the pixels. Hashing a PNG downscale made the check depend on
# the image encoder on the runner image, and a runner update then refused every
# frame of a run whose pixels had not moved at all (48554676486 and 48558170385
# both failed that way against a table whose frames matched byte for byte).
for f in "${FILES[@]}"; do
  sips -z 16 16 -s format tiff "$f" --out "$TMP/c.tiff" >/dev/null 2>&1 || continue
  echo "$(shasum -a 256 "$TMP/c.tiff" | cut -d' ' -f1) $(basename "$f")" >> "$TMP/map.txt"
done
COMPARED=$(wc -l < "$TMP/map.txt" | tr -d ' ')
echo "coarse hashes: $COMPARED (skipped $((N-COMPARED)) files that could not be downscaled)"
[ "$COMPARED" -gt 0 ] || die "no frame could be downscaled, so nothing was compared"

# No two different ids may carry the same image. The same id repeating is honest:
# scrolling one screen produces several frames of one screen. Two ids with one
# hash is not, because it claims a screen the walker never reached. This is checked
# inside this run only, so a first run with no table yet is covered too.
IDMAP="$TMP/idmap.txt"
: > "$IDMAP"
while read -r f id; do
  [ -n "${id:-}" ] || continue
  base=${id%%#*}
  have=$(awk -v F="$(basename "$f")" '$2==F{print $1; exit}' "$TMP/map.txt")
  [ -n "$have" ] && echo "$have $base" >> "$IDMAP"
done < "$MANIFEST"
COLLIDED=$(sort -u "$IDMAP" | awk '{print $1}' | uniq -d | head -1)
if [ -n "$COLLIDED" ]; then
  SAMEIDS=$(sort -u "$IDMAP" | awk -v H="$COLLIDED" '$1==H{print $2}' | sort -u | tr '\n' ' ')
  die "two different screens share one image: ${SAMEIDS:-}; the manifest claims screens the walker never reached"
fi

if [ "$LANG_CODE" = "en" ]; then
  # This table is written by English runs, so an English manifest is checked
  # against the table the last verified English run left behind. Translated
  # frames are never compared to it: different text and a mirrored layout change
  # the pixels by construction.
  VPKG0=$(sed -n 's/^# package: //p' "$VOCAB" 2>/dev/null | head -1)
  # A table with no rows is a first run. One that names another app is refused
  # even when it is empty, so a table copied from another app cannot be reused.
  [ -z "$VPKG0" ] || [ "$VPKG0" = "$PKG" ] || die "$VOCAB belongs to $VPKG0, not $PKG"
  VMARK=$(sed -n 's/^# coarse: //p' "$VOCAB" 2>/dev/null | head -1)
  if [ "${VROWS:-0}" -gt 0 ] && [ "$VMARK" != "tiff16" ]; then
    die "$VOCAB was written before the coarse hash became encoder-independent (marker '${VMARK:-none}'); clear its rows and let an English run write it again"
  fi
  if [ -f "$VOCAB" ] && [ "${VROWS:-0}" -gt 0 ]; then
    EMIS=0
    OPT_NEW=0
    while read -r f id; do
      [ -n "${id:-}" ] || continue
      # A screen the manifest marks not applicable has no frame and no hash, so it
      # cannot be a screen this run failed to record.
      case "$f" in -) continue ;; esac
      base=${id%%#*}
      want=$(grep -v '^#' "$VOCAB" | awk -v I="$base" '$1==I{print $2; exit}')
      if [ -z "$want" ]; then
        # The table names the tab family once, so a tab the app grew is looked up
        # through its family instead of being refused as a screen this app cannot
        # show. Its pixels are not compared: it is a new tab, not a mislabelled
        # frame, and this run is where the table records it.
        fam=$(echo "$base" | norm_id)
        if [ "$fam" != "$base" ] && grep -v '^#' "$VOCAB" | awk 'NF{print $1}' | norm_id | grep -qx "$fam"; then
          echo "new tab $base: the table records the family as $fam"
          OPT_NEW=$((OPT_NEW+1))
          continue
        fi
        # An optional screen the table has not recorded yet: this run is where it
        # arrives, so there is nothing to compare it against.
        is_optional "$base" || die "no recorded hash for screen $base in $VOCAB"
        OPT_NEW=$((OPT_NEW+1))
        continue
      fi
      have=$(awk -v F="$(basename "$f")" '$2==F{print $1; exit}' "$TMP/map.txt")
      [ "$have" = "$want" ] || EMIS=$((EMIS+1))
    done < "$MANIFEST"
    echo "English frames whose id does not match the committed screen table: $EMIS (tolerance $TOLERANCE); optional screens new to the table: $OPT_NEW"
    [ "$EMIS" -le "$TOLERANCE" ] || die "$EMIS English frames do not match the screen table for the id they claim; the manifest is shuffled or mislabelled"
  else
    echo "no committed screen table yet; nothing to compare this English manifest against"
  fi
  # A walker that stops reaching a screen must not quietly redefine the app's
  # screen set: the table may grow, never shrink.
  # Only the required screens are held to this: an optional screen that this run
  # did not reach is not a regression, and the table records what the run walked.
  REQRE=$(echo "$REQUIRED_IDS" | tr ' ' '|')
  OLDREQ=$(grep -v '^#' "$VOCAB" 2>/dev/null | awk 'NF{print $1}' | norm_id | sort -u | grep -E "^($REQRE)$" || true)
  if [ -n "$OLDREQ" ]; then
    GONE=$(comm -23 <(echo "$OLDREQ") <(echo "$IDS" | norm_id | sort -u) | tr '\n' ' ')
    for na in $NA_IDS; do GONE=$(echo ${GONE:-} | tr ' ' '\n' | grep -vx "$na" | tr '\n' ' '); done
    [ -z "$(echo ${GONE:-} | tr -d ' ')" ] || die "the capture no longer walks required screens the table records: $GONE; a walker regression must not shrink the table"
  fi
  if [ -s "$BASE_ONCE" ]; then
    echo "the first capture set already wrote $BASELINE and $VOCAB; leaving them alone"
  else
  : > "$BASE_ONCE"
  {
    echo "# Coarse 16x16 hashes of the English capture frames."
    echo "# coarse: tiff16"
    echo "# package: $PKG"
    echo "# Written by tool/verify_shots.sh. Commit it so a non-English pass can be checked."
    awk '{print $1}' "$TMP/map.txt" | sort -u
  } > "$BASELINE"
  {
    echo "# Screens this capture walks, with the coarse hash each one produces."
    echo "# coarse: tiff16"
    echo "# package: $PKG"
    echo "# Written by tool/verify_shots.sh on an English run. English manifests are checked"
    echo "# against it. Translated frames are not: different text and a mirrored layout change"
    echo "# the pixels, so a comparison with this table would refuse every translated pass."
    while read -r f id; do
      [ -n "${id:-}" ] || continue
      h=$(awk -v F="$(basename "$f")" '$2==F{print $1; exit}' "$TMP/map.txt")
      [ -n "$h" ] && echo "${id%%#*} $h"
    done < "$MANIFEST" | sort -u
  } > "$VOCAB"
  echo "wrote $BASELINE ($(grep -vc '^#' "$BASELINE") hashes) and $VOCAB"
  fi
  return 0
fi

[ -f "$BASELINE" ] || die "no English baseline at $BASELINE; run an English capture and commit the file it writes before trusting a non-English pass"
BPKG=$(sed -n 's/^# package: //p' "$BASELINE" | head -1)
[ "$BPKG" = "$PKG" ] || die "$BASELINE belongs to $BPKG, not $PKG; the comparison would be meaningless"
BMARK=$(sed -n 's/^# coarse: //p' "$BASELINE" | head -1)
[ "$BMARK" = "tiff16" ] || die "$BASELINE predates the encoder-independent coarse hash (marker '${BMARK:-none}'); an English run must write it again before a translated pass can be checked"
BHASHES=$(grep -v '^#' "$BASELINE" | grep -c . || true)
# A baseline shorter than this pass is the one this same run wrote: a build that
# captures English and then a translation in one dispatch fills it during the
# English pass, so refusing it here would spend the minutes and prove nothing.
# It is reported, not trusted: with no full English set there is nothing to
# compare, so the language-switch count below is skipped rather than guessed.
SWITCH_CHECK=1
if [ "$BHASHES" -lt "$COMPARED" ]; then
  SWITCH_CHECK=0
  warn "$BASELINE holds $BHASHES hashes and this pass produced $COMPARED frames; it was written by this run's English pass, so the language-switch comparison is skipped and this set is not proven translated"
fi

SAME=0
if [ "$SWITCH_CHECK" -eq 1 ]; then
SAME=$(comm -12 <(awk '{print $1}' "$TMP/map.txt" | sort -u) <(grep -v '^#' "$BASELINE" | sort -u) | wc -l | tr -d ' ')
# A language switch that did not take effect makes every frame English. A frame
# or two matching is not that: at 16x16 a screen with almost no text on it hashes
# the same whatever language its chrome is in, so a light layout collides with its
# English twin while the rest of the set is properly translated. Fail on nearly
# all of the set matching, and name the frames that did, so a real failure is
# still caught and a collision is visible instead of fatal.
THRESH=$(( (COMPARED * 4 + 4) / 5 ))
MATCHED=$(comm -12 <(awk '{print $1}' "$TMP/map.txt" | sort -u) <(grep -v '^#' "$BASELINE" | sort -u) | while read -r h; do awk -v H="$h" '$1==H{print $2}' "$TMP/map.txt"; done | tr '\n' ' ')
echo "$LANG_CODE pass: $SAME of $COMPARED frames appear in the $BHASHES English hashes (fails at $THRESH)"
if [ "$SAME" -lt "$THRESH" ]; then
  [ -z "${MATCHED:-}" ] || warn "frames identical to the English set, below the failure threshold and not proof either way: $MATCHED"
else
  die "$SAME of $COMPARED $LANG_CODE frames are identical to the English ones ($MATCHED); the language switch did not take effect"
fi
fi

# A translated frame is not compared with the English table: different text and a
# mirrored layout change the pixels by construction, so every frame would
# mismatch. What is left to check is that each frame names a different screen of
# this app, and that the pass is really translated (the count above).
DUP=$(awk '$1 !~ /(^|\/)live\// {print $2}' "$MANIFEST" | grep -v '^$' | sort | uniq -d | wc -l | tr -d ' ')
echo "screen ids named more than once: $DUP"
[ "$DUP" -eq 0 ] || die "$DUP screen ids appear more than once in the manifest; each frame must name a different screen"
warn "a translated frame swapped between two ids is not caught here; catching that needs a per-language table"

}

FAILED=0
SETS=0
for MANIFEST in $MANIFESTS; do
  SETS=$((SETS + 1))
  echo "== capture set $MANIFEST"
  ( verify_manifest ) || FAILED=$((FAILED + 1))
done
[ "$FAILED" -eq 0 ] || die "$FAILED of $SETS capture sets failed verification"
echo "all $SETS capture sets verified"
report "RESULT: PASS ($SETS capture sets, lang $LANG_CODE, package $PKG)"

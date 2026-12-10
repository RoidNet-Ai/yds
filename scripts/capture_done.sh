#!/bin/bash
# The capture rule, in one place.
#
# Every app repo carries this exact file and pins its sha256 in
# test/capture_rule_test.dart, so a copy edited in one repo fails that repo's own
# gate instead of drifting from the others until someone notices.
#
#   . scripts/capture_done.sh
#   capture_done "$DIR"          # true when the walker wrote a full set there
#   $CAPTURE_ALARM_SECONDS       # per-attempt alarm for the capture process
#
# A capture is done when the walker wrote a manifest naming at least
# CAPTURE_MIN_SHOTS frames that exist. flutter test can exit non-zero after a
# complete set, because its teardown terminates the app on the simulator and that
# fails when the app has already gone, so the frames decide and the exit code does
# not. tool/verify_shots.sh still owns the real check: distinctness, the screen
# table, the language switch.
#
# Run it on its own for the self-test: bash scripts/capture_done.sh --selftest

CAPTURE_MIN_SHOTS=${CAPTURE_MIN_SHOTS:-5}
# One value for every repo and every runner. 25 minutes covers a first pass's
# Swift Package fetch and Xcode build plus the walk, on the slowest app here.
CAPTURE_ALARM_SECONDS=${CAPTURE_ALARM_SECONDS:-1500}

capture_done() {
  local dir=$1 manifest f n
  [ -n "$dir" ] || return 1
  manifest="$dir/manifest.txt"
  [ -f "$manifest" ] || return 1
  n=$(grep -c '^/' "$manifest" 2>/dev/null)
  [ "${n:-0}" -ge "$CAPTURE_MIN_SHOTS" ] || return 1
  while read -r f _; do
    [ -n "$f" ] || continue
    [ -f "$f" ] || return 1
  done < <(grep '^/' "$manifest")
  return 0
}

_capture_selftest() {
  local tmp rc=0 i
  tmp=$(mktemp -d)
  mkdir -p "$tmp/full" "$tmp/short" "$tmp/missing"
  for i in 1 2 3 4 5; do
    : > "$tmp/full/0$i.png"
    printf '%s\n' "$tmp/full/0$i.png shot$i#$i" >> "$tmp/full/manifest.txt"
  done
  for i in 1 2 3; do
    : > "$tmp/short/0$i.png"
    printf '%s\n' "$tmp/short/0$i.png shot$i#$i" >> "$tmp/short/manifest.txt"
  done
  for i in 1 2 3 4 5; do
    printf '%s\n' "$tmp/missing/0$i.png shot$i#$i" >> "$tmp/missing/manifest.txt"
  done
  capture_done "$tmp/full" || { echo "selftest: a full set was refused"; rc=1; }
  capture_done "$tmp/short" && { echo "selftest: a three-frame set was accepted"; rc=1; }
  capture_done "$tmp/missing" && { echo "selftest: a manifest naming files that do not exist was accepted"; rc=1; }
  capture_done "$tmp/nothing" && { echo "selftest: a directory with no manifest was accepted"; rc=1; }
  capture_done "" && { echo "selftest: an empty argument was accepted"; rc=1; }
  [ "${CAPTURE_ALARM_SECONDS:-0}" -gt 0 ] || { echo "selftest: no alarm"; rc=1; }
  rm -rf "$tmp"
  [ "$rc" -eq 0 ] && echo "capture_done.sh selftest ok (min shots $CAPTURE_MIN_SHOTS, alarm ${CAPTURE_ALARM_SECONDS}s)"
  return "$rc"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  case "${1:-}" in
    --selftest) _capture_selftest; exit $? ;;
    *) echo "usage: bash scripts/capture_done.sh --selftest" >&2; exit 2 ;;
  esac
fi

#!/bin/bash
# capture_run.sh - run the screenshot walk and end it on the flush.
#
#   bash tool/capture_run.sh <shots-dir> <udid> <lang> [test-file]
#
#   bash tool/capture_run.sh --selftest
#
# One mechanism per job
# --------------------
# A capture ends on its flush; everything else ends on silence. This script is
# the whole of a capture step: run it and nothing else. Do NOT wrap it in
# tool/stall_guard.sh - this script already contains the silence rule, so two
# guards on one child would race, and whichever fired first would decide the
# outcome by accident. stall_guard.sh stays what it is: the guard for long
# commands that have no flush to wait for.
#
# Why a flush and not an exit code
# --------------------------------
# `flutter test integration_test/<walker>.dart -d <simulator>` can print
# "1 test passed" and then sit for the rest of the job while its own teardown
# tries to terminate the app on the simulator. Two device passes here ended that
# way: one had the app already gone, so the runner's terminate found nothing to
# terminate and the step stalled for 25 minutes; one without any exit printed
# "1 test passed" and hung in the same place. Neither is a walk failure.
#
# So the capture is what the walker writes. The walker prints
# "FLUSH ok frames=N" once its frames are on disk and its manifest names them,
# and that line ends the run here. This is a gate, not a guard: exit 0 means the
# frames are the capture. A silence guard can only say the child went quiet, so
# a workflow reading its 66 as failure throws away a finished set and one reading
# it as success keeps a set that never flushed.
#
# Each attempt starts from an empty shots directory
# -------------------------------------------------
# A manifest left by an earlier attempt reads as a finished set the moment the
# runner starts, so the frames are cleared first. It is the same defect as a
# self-exit inside the test body, which turned a complete capture into "0 tests
# passed": the instrument was describing something other than the capture.
#
# The stall rule, and when it is armed
# ------------------------------------
# Every screen prints a line, so a runner that has printed nothing new for
# STALL_SECONDS is not walking. A total-time cap cannot do this job: it is either
# shorter than a cold build (which is how a 900-second alarm killed four of eight
# shots on a real pass) or too long to catch a hang. The ceiling is a backstop
# far above any honest run, and it prints a different line and a different status
# so the two failures never share one code.
#
# The silence rule is armed by the walker's first frame line and not before.
# Before the first "SHOT n <screen>", silence is compiling, and a fixed number
# there is a stopwatch wearing a stall detector's clothes: it is right for the
# machine it was measured on and wrong for an uncached one, and when it is wrong
# it reports a stall on a build that was working. Only the ceiling bounds the
# build.
#
# The number, measured rather than picked: in a real cold-build log (kpssales,
# build 6b1b25db3fd575f61bd3da0a) the longest honest silence is
# "Running Xcode build..." to "Xcode build done. 321.8s" - 322 seconds with
# nothing in between. The Swift Package fetch is not silent, it prints one
# "Fetching from <repo>..." line per package (18 of them), so it keeps the log
# moving. STALL_SECONDS=600 against a 322-second worst honest silence is margin,
# not a round number somebody liked: do not raise it for safety or lower it for
# speed without re-measuring, because after the first frame the five minutes are
# what catches a walk that has stopped.
#
# Exit status describes the capture:
#   0  the walker flushed; the frames are on disk
#   1  the runner ended without flushing
#   3  killed: no new output for STALL_SECONDS
#   4  killed: the hard ceiling was reached without a flush
#   2  usage error
#
# The selftest, `--selftest`, proves five cases and prints one line when they all
# hold: (1) a stub that flushes and then hangs in its teardown is ended on the
# flush and returns 0; (2) a stub that prints a frame and goes silent is killed by
# the stall rule and returns 3; (3) a stub that dies without flushing returns 1;
# (4) a stale frame and manifest from an earlier attempt do not survive the start
# of the next one; (5) a stub that is silent from the start and never prints a
# frame is ended by the ceiling and returns 4, because the silence rule is not
# armed until a frame has been written.
#
# Env: STALL_SECONDS (default 300), CEILING_SECONDS (default 2400),
#      CAPTURE_CMD (default "flutter test"; selftest sets "bash").

set -u

FLUSH_RE='FLUSH ok frames=[0-9]+'
STALL_SECONDS=${STALL_SECONDS:-300}
CEILING_SECONDS=${CEILING_SECONDS:-2400}

_usage() {
  echo "usage: bash tool/capture_run.sh <shots-dir> <udid> <lang> [test-file]" >&2
  exit 2
}

capture_run() {
  local shots=$1 udid=$2 lang=$3 test=${4:-integration_test/shots_test.dart}
  local runner=${CAPTURE_CMD:-flutter test}
  local log pid start now size last_size last_change flushed=0 verdict=1

  mkdir -p "$shots"
  # A manifest from an earlier attempt reads as a finished set the moment the
  # runner starts, so every attempt starts from an empty directory.
  rm -f "$shots"/*.png "$shots"/manifest.txt "$shots"/trace.txt
  log="$shots/capture.log"
  : > "$log"

  # shellcheck disable=SC2086
  $runner "$test" -d "$udid" \
    --dart-define=SHOT_DIR="$shots" --dart-define=SHOT_LANG="$lang" \
    > "$log" 2>&1 &
  pid=$!

  start=$(date +%s)
  last_change=$start
  last_size=0
  armed=0
  while kill -0 "$pid" 2>/dev/null; do
    sleep 5
    now=$(date +%s)
    if grep -qE "$FLUSH_RE" "$log"; then
      # Give the walker the few seconds it needs to finish writing, then end the
      # runner: everything after the flush is the teardown that hangs.
      sleep 10
      kill -9 "$pid" 2>/dev/null || true
      pkill -9 -f "$test" 2>/dev/null || true
      flushed=1
      break
    fi
    size=$(wc -c < "$log" 2>/dev/null || echo 0)
    if [ "$size" -ne "$last_size" ]; then
      last_size=$size
      last_change=$now
    fi
    # Armed by the walker's first frame line. Before it, silence is the build and
    # only the ceiling applies; a stall reported during a working build throws
    # away a run that had not started walking yet.
    if [ "$armed" -eq 0 ] && grep -qE '(^| )SHOT [0-9]+ ' "$log"; then
      armed=1
      last_change=$now
    fi
    if [ "$armed" -eq 1 ] && [ $((now - last_change)) -ge "$STALL_SECONDS" ]; then
      echo "capture_run: no new output for ${STALL_SECONDS}s, so the walk is not walking; killing the runner" >&2
      kill -9 "$pid" 2>/dev/null || true
      pkill -9 -f "$test" 2>/dev/null || true
      verdict=3
      break
    fi
    if [ $((now - start)) -ge "$CEILING_SECONDS" ]; then
      echo "capture_run: ${CEILING_SECONDS}s ceiling reached without a flush; killing the runner" >&2
      kill -9 "$pid" 2>/dev/null || true
      pkill -9 -f "$test" 2>/dev/null || true
      verdict=4
      break
    fi
  done
  wait "$pid" 2>/dev/null || true

  tail -40 "$log"
  if [ "$flushed" -eq 1 ]; then
    echo "capture_run: the walker flushed; the frames are the capture"
    return 0
  fi
  if [ "$verdict" -ne 1 ]; then
    echo "capture_run: ended without a flush (status $verdict)"
    return "$verdict"
  fi
  echo "capture_run: the runner ended without a flush"
  return 1
}

_selftest() {
  local tmp rc=0 code stub
  tmp=$(mktemp -d)

  # 1. A walk that flushes and then hangs in its teardown: ended on the flush.
  stub="$tmp/flush.sh"
  printf '%s\n' '#!/bin/bash' 'echo "SHOT 1 main"' 'sleep 1' 'echo "FLUSH ok frames=8"' 'sleep 600' > "$stub"
  chmod +x "$stub"
  CAPTURE_CMD=bash STALL_SECONDS=30 CEILING_SECONDS=120 \
    capture_run "$tmp/a" fake-udid en "$stub" > "$tmp/a.out" 2>&1
  code=$?
  [ "$code" -eq 0 ] || { echo "selftest: a flushed walk returned $code, wanted 0"; rc=1; }
  grep -q "the frames are the capture" "$tmp/a.out" || { echo "selftest: no flush verdict"; rc=1; }

  # 2. A walk that prints a frame and then stops: the stall rule, not the
  # ceiling. The "SHOT 1 main" line is what arms the rule, so do not remove it
  # while tidying this case - without it the stub is indistinguishable from a
  # build that has not started walking and this would prove case 5 instead.
  stub="$tmp/stall.sh"
  printf '%s\n' '#!/bin/bash' 'echo "SHOT 1 main"' 'sleep 600' > "$stub"
  chmod +x "$stub"
  CAPTURE_CMD=bash STALL_SECONDS=10 CEILING_SECONDS=600 \
    capture_run "$tmp/b" fake-udid en "$stub" > "$tmp/b.out" 2>&1
  code=$?
  [ "$code" -eq 3 ] || { echo "selftest: a stalled walk returned $code, wanted 3"; rc=1; }

  # 3. A runner that dies without flushing is a failed capture.
  stub="$tmp/dies.sh"
  printf '%s\n' '#!/bin/bash' 'echo "SHOT 1 main"' 'exit 1' > "$stub"
  chmod +x "$stub"
  CAPTURE_CMD=bash STALL_SECONDS=30 CEILING_SECONDS=120 \
    capture_run "$tmp/c" fake-udid en "$stub" > "$tmp/c.out" 2>&1
  code=$?
  [ "$code" -eq 1 ] || { echo "selftest: a runner that died returned $code, wanted 1"; rc=1; }

  # 4. A previous attempt's frames do not count as this attempt's set.
  mkdir -p "$tmp/d"
  : > "$tmp/d/01.png"
  printf '%s\n' "$tmp/d/01.png main#1" > "$tmp/d/manifest.txt"
  CAPTURE_CMD=bash STALL_SECONDS=10 CEILING_SECONDS=120 \
    capture_run "$tmp/d" fake-udid en "$stub" > "$tmp/d.out" 2>&1
  [ -f "$tmp/d/01.png" ] && { echo "selftest: an earlier attempt's frames survived"; rc=1; }

  # 5. A run that never prints a frame is a build, not a stalled walk: the
  # silence rule is unarmed until the first SHOT line, so the ceiling ends it.
  stub="$tmp/quiet.sh"
  printf '%s\n' '#!/bin/bash' 'sleep 600' > "$stub"
  chmod +x "$stub"
  CAPTURE_CMD=bash STALL_SECONDS=5 CEILING_SECONDS=15 \
    capture_run "$tmp/e" fake-udid en "$stub" > "$tmp/e.out" 2>&1
  code=$?
  [ "$code" -eq 4 ] || { echo "selftest: a run that never printed a frame returned $code, wanted 4 (the ceiling)"; rc=1; }
  grep -q "ceiling reached without a flush" "$tmp/e.out" || { echo "selftest: no ceiling line for a silent build"; rc=1; }

  rm -rf "$tmp"
  [ "$rc" -eq 0 ] && echo "capture_run.sh selftest ok"
  return "$rc"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  case "${1:-}" in
    --selftest) _selftest; exit $? ;;
    "") _usage ;;
    *) capture_run "$@" ;;
  esac
fi

#!/usr/bin/env bash
# Runs a test command and stops it when its tests stop moving (#1932).
#   Usage: scripts/test_watchdog.sh -- xcodebuild build test ...
# Since the macOS runner image 20261216, the simulator test step hangs mid-test in a different test each run and was only
# cut by the step's time limit, with nothing in the log to say what was stuck. This wrapper watches the test lines
# (Swift Testing « ◇ Test … started » / « ✔ … passed » / « ✘ … failed », XCTest « Test Case … started/passed/failed »).
# When none appears for SILENCE_MINUTES (default 10, ci.yml gives 20; FIRST_TEST_MINUTES, default 20, before the first one, which covers
# the build and the app launch: ci.yml gives 75, for the slow Intel machines;
# AFTER_TESTS_MINUTES, default 40, once every test has run and only the command's own end is awaited), it prints the last test lines and a system
# snapshot, samples xcodebuild, the app, the test runner and WebContent so the stuck stacks are in the log, stops the
# command and exits 124. Otherwise it exits with the command's own status.
# On the old image (20261123) the longest gap between two test lines was under 40 s. On 20261216 tests have stalled past
# 10 minutes and then passed (706 s in job 154850026047), together with an unresponsive WebContent process: a stall can be
# the machine as much as one test, so the report shows the last test lines and a system snapshot, not just a name.
set -uo pipefail

[ "${1-}" = "--" ] && shift
if [ "$#" -eq 0 ]; then
  echo "usage: $0 -- <command> [args...]" >&2
  exit 64
fi

silence=${SILENCE_SECONDS:-$(( ${SILENCE_MINUTES:-10} * 60 ))}
first=${FIRST_TEST_SECONDS:-$(( ${FIRST_TEST_MINUTES:-20} * 60 ))}
after=${AFTER_TESTS_SECONDS:-$(( ${AFTER_TESTS_MINUTES:-40} * 60 ))}
poll=${WATCHDOG_POLL_SECONDS:-30}
dir=$(mktemp -d)
log="$dir/output.log"
: > "$log"
test_line='(◇|✔|✘) Test |Test Case .* (started|passed|failed)'

# The command writes to the file and tail echoes it to the job log, so no pipe sits between the watchdog and the command:
# $pid is the command itself, and this runs on the runner image's bash 3.2 as well.
"$@" > "$log" 2>&1 &
pid=$!
tail -n +1 -f "$log" &
tailpid=$!
finish() { sleep 2; kill "$tailpid" 2>/dev/null; }

seen=0
last_move=$(date +%s)
while kill -0 "$pid" 2>/dev/null; do
  sleep "$poll"
  count=$(LC_ALL=C grep -acE "$test_line" "$log" || true)
  now=$(date +%s)
  if [ "$count" -ne "$seen" ]; then
    seen=$count
    last_move=$now
    continue
  fi
  limit=$silence
  phase=tests
  # xcodebuild took 9.5 minutes to finish a green run after its last test line (job 159596427525): a run whose tests all
  # passed must not be stopped, so that phase has its own limit.
  if [ "$seen" -eq 0 ]; then phase=before limit=$first
  elif LC_ALL=C grep -aqE '(✔|✘) Test run with ' "$log"; then phase=after limit=$after; fi
  if [ $(( now - last_move )) -ge "$limit" ] && kill -0 "$pid" 2>/dev/null; then
    # Simulator syslog is interleaved mid-line, so a « started » line is often split: take the last test lines as they
    # are, cut to their test part, instead of trusting one « started » match.
    last=$(LC_ALL=C grep -aoE "(◇|✔|✘) Test .{0,160}|Test Case .{0,160}" "$log" | tail -n 3 | tr '\n' ' ')
    # The output may stop mid-line: a newline first, or the runner sees no annotation.
    printf '\n'
    load=$(sysctl -n vm.loadavg 2>/dev/null | tr -d '{}' | awk '{print $1}')
    cores=$(sysctl -n hw.ncpu 2>/dev/null || echo 1)
    if [ "$phase" = before ]; then
      if LC_ALL=C grep -aq '\*\* BUILD SUCCEEDED \*\*' "$log"; then built="the build succeeded"; else built="the build had not finished"; fi
      echo "::error title=No test started::No test started within $(( limit / 60 )) min $(( limit % 60 )) s; $built. Load average ${load:-?} on ${cores} cores."
    elif [ "$phase" = after ]; then
      echo "::error title=Hang after the tests::Every test has run, but the command did not end within $(( limit / 60 )) min $(( limit % 60 )) s. Load average ${load:-?} on ${cores} cores. Last test lines: ${last:-none}"
    else
      echo "::error title=Test hang::No test started or finished for $(( limit / 60 )) min $(( limit % 60 )) s. Load average ${load:-?} on ${cores} cores. Last test lines: ${last:-none}"
    fi
    echo "::group::System snapshot"
    uptime; vm_stat 2>/dev/null | head -n 12; sysctl vm.swapusage 2>/dev/null
    ps -Ao pid,pcpu,pmem,etime,comm -r 2>/dev/null | head -n 25
    echo "::endgroup::"
    echo "::group::Samples of the stuck processes"
    # xcodebuild first: an app spawned suspended and never resumed sits at _dyld_start (job 154974083050), and only the
    # launcher's stacks say why. Then the hosted app (a process of the runner, so `sample` reads it), the test plumbing,
    # and at most 6 WebContent processes: the stalls seen so far came with « WebProcessProxy::didBecomeUnresponsive »,
    # and on a stalled runner each sample can take close to a minute.
    # Each sample is bounded (45 s), and so is the whole phase (180 s): on a saturated runner one sample of xcodebuild
    # once took 57 minutes (job 155020111213), which kept the runner as long as the step's own limit would have. Above
    # 4 times the core count of load average, the samples are skipped: the snapshot above already says why.
    if awk -v l="${load:-0}" -v c="$cores" 'BEGIN { exit !(l > 4 * c) }'; then
      echo "Samples skipped: load average ${load} is above 4 x ${cores} cores."
    else
      pids="$pid $(pgrep -f '/SwiftHFR\.app/SwiftHFR|xctest|XCTRunner|debugserver|testmanagerd' || true)"
      pids="$pids $(pgrep -f 'com\.apple\.WebKit\.WebContent' | head -n 6 || true)"
      phase_end=$(( $(date +%s) + 180 ))
      for p in $pids; do
        if [ "$(date +%s)" -ge "$phase_end" ]; then
          echo "Sampling stopped: the 180-second budget is spent."
          break
        fi
        echo "--- sample of pid $p: $(ps -o command= -p "$p" 2>/dev/null | cut -c1-200)"
        if ! command -v sample > /dev/null; then
          echo "sample is not available"
          break
        fi
        sample "$p" 2 -file "$dir/sample-$p.txt" > /dev/null 2>&1 &
        sampler=$!
        ( sleep 45; kill -KILL "$sampler" ) > /dev/null 2>&1 &
        killer=$!
        if wait "$sampler" 2>/dev/null && [ -s "$dir/sample-$p.txt" ]; then
          head -n 400 "$dir/sample-$p.txt"
        else
          echo "sample failed or took more than 45 s for pid $p"
        fi
        kill "$killer" 2>/dev/null
      done
    fi
    echo "::endgroup::"
    kill -TERM "$pid" 2>/dev/null
    sleep 15
    kill -KILL "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null
    finish
    exit 124
  fi
done

wait "$pid"
status=$?
finish
exit "$status"

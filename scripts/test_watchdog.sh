#!/usr/bin/env bash
# Runs a test command and stops it when its tests stop moving (#1932).
#   Usage: scripts/test_watchdog.sh -- xcodebuild build test ...
# Since the macOS runner image 20261216, the simulator test step hangs mid-test in a different test each run and was only
# cut by the step's 85-minute limit, with nothing in the log to say what was stuck. This wrapper watches the test lines
# (Swift Testing « ◇ Test … started » / « ✔ … passed » / « ✘ … failed », XCTest « Test Case … started/passed/failed »).
# When none appears for SILENCE_MINUTES (default 10; FIRST_TEST_MINUTES, default 30, before the first one, which covers
# the build and the simulator launch), it prints the last test started, samples the app and test-runner processes so
# the stuck stacks are in the log, stops the command and exits 124. Otherwise it exits with the command's own status.
# The longest single test seen on a green run takes 78 s, so 10 minutes without a test line is a hang, not a slow test.
set -uo pipefail

[ "${1-}" = "--" ] && shift
if [ "$#" -eq 0 ]; then
  echo "usage: $0 -- <command> [args...]" >&2
  exit 64
fi

silence=${SILENCE_SECONDS:-$(( ${SILENCE_MINUTES:-10} * 60 ))}
first=${FIRST_TEST_SECONDS:-$(( ${FIRST_TEST_MINUTES:-30} * 60 ))}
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
  count=$(grep -cE "$test_line" "$log" || true)
  now=$(date +%s)
  if [ "$count" -ne "$seen" ]; then
    seen=$count
    last_move=$now
    continue
  fi
  limit=$silence
  [ "$seen" -eq 0 ] && limit=$first
  if [ $(( now - last_move )) -ge "$limit" ] && kill -0 "$pid" 2>/dev/null; then
    started=$(grep -E '◇ Test .* started|Test Case .* started' "$log" | tail -n 1)
    echo "::error title=Test hang::No test started or finished for $(( limit / 60 )) min $(( limit % 60 )) s. Last test started: ${started:-none}"
    echo "::group::Samples of the stuck processes"
    # The hosted tests run inside the app on the simulator, which is a process of the runner: `sample` reads its stacks.
    for p in $(pgrep -f '/SwiftHFR\.app/SwiftHFR|xctest|XCTRunner' || true); do
      echo "--- sample of pid $p: $(ps -o command= -p "$p" 2>/dev/null | cut -c1-200)"
      if command -v sample > /dev/null; then
        sample "$p" 5 -file "$dir/sample-$p.txt" > /dev/null 2>&1 && head -n 400 "$dir/sample-$p.txt"
      fi
    done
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

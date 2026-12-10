#!/usr/bin/env python3
"""Zero-tests guard: runs a test command and fails when it ran no test (LESSONS L01, L72; standard library only).

A filter that matches nothing (a Swift Testing name without its `()`, a typo in `-only-testing`, `--filter`, `-k` or
a cargo test name) leaves most runners green with zero tests run. This script runs the command, passes its output
through (stdout and stderr merged), reads the counter its runner prints and checks that at least one test ran.
Counters read, per runner:
  xcodebuild, swift  XCTest `Executed N tests` and Swift Testing `Test run with N tests`
  pytest             the summary line: passed, failed, error(s), xfailed, xpassed (skipped and deselected did not run)
  cargo              each `test result:` line: passed + failed (ignored and filtered out did not run)
A skipped test did not run for pytest and cargo (ignored); XCTest and Swift Testing count it in their totals, so an
all-skipped Swift run passes. Colour codes (CARGO_TERM_COLOR, --color=yes) are removed before reading.
A run passes when one counter line says at least one test ran: a command that runs two filtered runs is guarded as a
whole, so give each filter its own guard. A reformatter (xcbeautify, xcpretty) may drop the counters: guard the raw
command and pipe its output afterwards. A quiet mode without summary (pytest -qq, --no-summary) has no counter.
Usage: tests-ran.py <xcodebuild|swift|pytest|cargo> -- <command> [arguments...]
  e.g. python3 .harness/scripts/tests-ran.py swift -- swift test --filter 'ReaderTests/opensLink()'
  The command runs without a shell; for a pipeline, `-- bash -c '...'`.
Exit codes: the command's own when it fails; 0 at least one test ran; 1 zero tests ran; 2 could not check (unknown
runner: the command is not run; or no counter in the output; never reported as OK; a step of the seeded
local-check.sh shows it as FAILED (exit 2)); 64 usage error; 126 / 127 command not executable / not found.
"""
import os
import re
import subprocess
import sys

XC = [re.compile(r"\bExecuted (\d+) tests?, with\b"), re.compile(r"\bTest run with (\d+) tests?\b")]
PYTEST_SUMMARY = re.compile(r"\b(?:\d+ (?:passed|failed|errors?|skipped|deselected|xfailed|xpassed|warnings?)"
                            r"|no tests ran)\b.* in [\d.]+s\b")
PYTEST_RAN = re.compile(r"\b(\d+) (?:passed|failed|errors?|xfailed|xpassed)\b")
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]|[\x0e\x0f]")
CARGO = re.compile(r"^test result: \w+\. (\d+) passed; (\d+) failed;")


def xc_count(line):
    for pattern in XC:
        m = pattern.search(line)
        if m:
            return int(m.group(1))
    return None


def pytest_count(line):
    if not PYTEST_SUMMARY.search(line):
        return None
    return sum(int(n) for n in PYTEST_RAN.findall(line))


def cargo_count(line):
    m = CARGO.match(line.strip())
    return int(m.group(1)) + int(m.group(2)) if m else None


RUNNERS = {"xcodebuild": xc_count, "swift": xc_count, "pytest": pytest_count, "cargo": cargo_count}


def usage(message):
    print(f"tests-ran: {message}\nusage: tests-ran.py <{'|'.join(RUNNERS)}> -- <command> [arguments...]",
          file=sys.stderr)
    return 64


def main(argv):
    if len(argv) < 3 or argv[1] != "--":
        return usage("expected a runner, then --, then the test command")
    runner, command = argv[0], argv[2:]
    count = RUNNERS.get(runner)
    if count is None:
        print(f"tests-ran: could not check: unknown runner {runner!r} (known: {', '.join(RUNNERS)}); "
              "the command was not run", file=sys.stderr)
        return 2
    try:
        proc = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    except OSError as err:
        print(f"tests-ran: cannot run {command[0]!r}: {err}", file=sys.stderr)
        return 127 if isinstance(err, FileNotFoundError) else 126
    found = []  # only the counts are kept: a long log is streamed, never held in memory
    out = sys.stdout.buffer
    for raw in proc.stdout:
        if out is not None:
            try:
                out.write(raw)
                out.flush()
            except BrokenPipeError:  # the reader left (`| head`): keep counting, the verdict stays the runner's
                out = None
                os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())  # no flush error at exit
        n = count(ANSI.sub("", raw.decode("utf-8", "replace")))
        if n is not None:
            found.append(n)
    rc = proc.wait()
    if rc != 0:
        return rc if rc > 0 else 128 - rc  # killed by a signal: the shell's convention
    if not found:
        print(f"tests-ran: could not check: no {runner} test counter in the output "
              "(reformatted output? see the header of tests-ran.py)", file=sys.stderr)
        return 2
    ran = max(found)
    if ran == 0:
        print(f"tests-ran: 0 tests ran: the filter matched no test ({runner}); check the test names", file=sys.stderr)
        return 1
    print(f"tests-ran: {ran} test{'s' if ran > 1 else ''} ran ({runner})", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

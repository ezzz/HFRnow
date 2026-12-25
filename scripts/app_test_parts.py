#!/usr/bin/env python3
"""The two parts of the app test suite (#2044): turns .github/app-test-part1.txt into xcodebuild arguments.

  app_test_parts.py 1      -> -only-testing:SwiftHFRTests/<Suite> ... (the listed suites)
  app_test_parts.py 2      -> -skip-testing:SwiftHFRTests/<Suite> ... (everything else)
  app_test_parts.py check  -> validates the list (format, no duplicate, each suite exists in App/SwiftHFRTests, none quarantined)

A suite with a quarantined test (.github/flaky-tests.txt) is refused in part 1: `-only-testing` wins over `-skip-testing` (man xcodebuild),
so the quarantined test would run in the required check.
"""
import re
import sys
from pathlib import Path

import flaky_tests

ROOT = Path(__file__).resolve().parent.parent
LIST = ROOT / ".github/app-test-part1.txt"
TESTS = ROOT / "App/SwiftHFRTests"
FLAGS = {"1": "-only-testing", "2": "-skip-testing"}


def suites(path=LIST):
    """The listed suites; a malformed line or an empty list raises ValueError (an empty part 1 would run every test twice)."""
    found = []
    for number, raw in enumerate(path.read_text().splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if not re.fullmatch(r"[A-Za-z0-9_]+", line):
            raise ValueError(f"{path.name}:{number}: expected one suite name, got {line!r}")
        found.append(line)
    if not found:
        raise ValueError(f"{path.name}: no suite")
    return found


def problems(path=LIST, tests=TESTS, quarantine=flaky_tests.LIST):
    try:
        listed = suites(path)
    except ValueError as error:
        return [str(error)]
    text = "\n".join(p.read_text() for p in tests.rglob("*.swift"))
    out = [f"{name}: listed twice" for name in sorted({n for n in listed if listed.count(n) > 1})]
    held = {test_id.split("/")[1] for test_id, _ in flaky_tests.entries(quarantine)}
    out += [f"{name}: holds a quarantined test, leave it to part 2" for name in listed if name in held]
    return out + [f"{name}: no such suite under {tests.name}" for name in listed if not re.search(rf"\b(?:struct|class)\s+{name}\b", text)]


def main(argv):
    mode = argv[1] if len(argv) > 1 else ""
    if mode == "check":
        found = problems()
        for line in found:
            print(line, file=sys.stderr)
        return 1 if found else 0
    if mode in FLAGS:
        print("\n".join(f"{FLAGS[mode]}:SwiftHFRTests/{name}" for name in suites()))
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))

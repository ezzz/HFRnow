#!/usr/bin/env python3
"""Quarantine list of flaky app tests (#1571): turns .github/flaky-tests.txt into xcodebuild arguments.

  flaky_tests.py skip   -> -skip-testing:<id> ... (the required run)
  flaky_tests.py only   -> -only-testing:<id> ... (the non-required quarantine run)
  flaky_tests.py check  -> validates the list (format, an issue per entry, no duplicate, the test exists in App/SwiftHFRTests)
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIST = ROOT / ".github/flaky-tests.txt"
TESTS = ROOT / "App/SwiftHFRTests"
ENTRY = re.compile(r"^(?P<id>[A-Za-z0-9_]+/[A-Za-z0-9_]+/[A-Za-z0-9_]+\((?:[A-Za-z0-9_]+:)*\))\s+#(?P<issue>[0-9]+)$")


def entries(path=LIST):
    """(test id, issue) per entry; a malformed line raises ValueError."""
    found = []
    for number, raw in enumerate(path.read_text().splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        match = ENTRY.match(line)
        if not match:
            raise ValueError(f"{path.name}:{number}: expected '<Target>/<Suite>/<function>(labels:)  #<issue>', got {line!r}")
        found.append((match["id"], match["issue"]))
    return found


def problems(path=LIST, tests=TESTS):
    out = []
    try:
        listed = entries(path)
    except ValueError as error:
        return [str(error)]
    sources = "\n".join(p.read_text() for p in tests.rglob("*.swift"))
    seen = set()
    for test_id, _ in listed:
        if test_id in seen:
            out.append(f"{test_id}: listed twice")
        seen.add(test_id)
        _, suite, function = test_id.split("/")
        name = function.split("(")[0]
        if not re.search(rf"\b(struct|class|extension|enum)\s+{suite}\b", sources):
            out.append(f"{test_id}: no suite {suite} in {tests.name}")
        if not re.search(rf"\bfunc\s+{name}\s*\(", sources):
            out.append(f"{test_id}: no function {name} in {tests.name}")
    return out


def main(argv):
    mode = argv[1] if len(argv) > 1 else ""
    if mode == "check":
        found = problems()
        for line in found:
            print(line, file=sys.stderr)
        return 1 if found else 0
    if mode in ("skip", "only"):
        print("\n".join(f"-{mode}-testing:{test_id}" for test_id, _ in entries()))
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))

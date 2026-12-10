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


def signatures(text, suite, name):
    """`name(label:label:)` of every `func name` declared in the body of `suite` or of an extension of it."""
    found = []
    for decl in re.finditer(rf"\b(?:struct|class|enum|extension)\s+{suite}\b[^{{]*{{", text):
        depth, i = 1, decl.end()
        while i < len(text) and depth:
            depth += {"{": 1, "}": -1}.get(text[i], 0)
            i += 1
        body = text[decl.end():i]
        for fn in re.finditer(rf"\bfunc\s+{name}\s*\(", body):
            depth, j = 1, fn.end()
            while j < len(body) and depth:
                depth += {"(": 1, ")": -1}.get(body[j], 0)
                j += 1
            params, level, cur = [], 0, ""
            for ch in body[fn.end():j - 1]:
                level += {"(": 1, "[": 1, "<": 1, ")": -1, "]": -1, ">": -1}.get(ch, 0)
                if ch == "," and level == 0:
                    params.append(cur)
                    cur = ""
                else:
                    cur += ch
            if cur.strip():
                params.append(cur)
            found.append(name + "(" + "".join(p.strip().split(":")[0].split()[0] + ":" for p in params) + ")")
    return found


def problems(path=LIST, tests=TESTS):
    out = []
    try:
        listed = entries(path)
    except ValueError as error:
        return [str(error)]
    sources = {p: p.read_text() for p in tests.rglob("*.swift")}
    seen = set()
    for test_id, _ in listed:
        if test_id in seen:
            out.append(f"{test_id}: listed twice")
        seen.add(test_id)
        _, suite, function = test_id.split("/")
        name = function.split("(")[0]
        labels = function[len(name):]
        found = [sig for text in sources.values() for sig in signatures(text, suite, name)]
        if not found:
            out.append(f"{test_id}: no function {name} in the body of {suite} (or its extensions) under {tests.name}")
        elif f"{name}{labels}" not in found:
            out.append(f"{test_id}: the labels do not match; the source has {', '.join(found)}")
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

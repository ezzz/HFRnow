#!/usr/bin/env python3
"""The changed paths of a PR, without the Swift files that only gain a licence header (`Detect app changes` in ci.yml).

  python3 scripts/ci_header_only.py origin/dev-swift

prints the paths of `git diff <base>...HEAD`, one per line. A Swift file is left out when its only change is the licence
header at its very top (in a package manifest, after its first line, the tools version): the compiler sees the same
code, and the Linux jobs still build and test the engine and lint every file. No other comment counts as a header, since
some app tests read comments. A diff this script does not recognise keeps its path, and a failing git fails the script:
the macOS jobs then run. Standard library only.
"""
import re
import subprocess
import sys

MANIFEST = re.compile(r"^Packages/[^/]+/Package(@swift-[^/]+)?\.swift$")
# A pure insertion before line 1, or after it in a package manifest.
TOP_HUNK = re.compile(r"^@@ -0,0 \+1(,\d+)? @@")
MANIFEST_HUNK = re.compile(r"^@@ -1,0 \+2(,\d+)? @@")
HEADER_LINE = re.compile(r"\+(// SPDX-License-Identifier: [\w.+-]+|// Copyright © \d{4} [\w ./-]+|// swiftlint:disable file_length|)")
# Whatever the machine's git configuration says.
GIT_DIFF = ("git", "-c", "core.quotePath=false", "-c", "diff.noprefix=false", "-c", "diff.mnemonicPrefix=false", "diff",
            "--no-ext-diff", "--no-textconv", "--no-color", "--no-renames")


def header_only(diff):
    """The Swift files of a `git diff --unified=0` whose only change is the licence header added at the top."""
    found = set()
    for section in re.split(r"^diff --git ", diff, flags=re.MULTILINE)[1:]:
        lines = section.split("\n")
        if lines[-1] == "":
            lines.pop()
        # Exactly: the names, `index`, `---`, `+++`, one hunk. A mode change, a new, deleted or binary file has other lines.
        if len(lines) < 6 or not lines[1].startswith("index ") or not lines[2].startswith("--- a/"):
            continue
        path = lines[2][len("--- a/"):].removesuffix("\t")  # git ends a name that holds a space with a tab
        if lines[3].removesuffix("\t") != f"+++ b/{path}" or not path.endswith(".swift"):
            continue
        hunk = MANIFEST_HUNK if MANIFEST.search(path) else TOP_HUNK
        if hunk.match(lines[4]) and all(HEADER_LINE.fullmatch(line) for line in lines[5:]):
            found.add(path)
    return found


def changed_paths(base):
    """The changed paths since `base`, header-only Swift files left out."""
    def diff(*options):
        output = subprocess.run([*GIT_DIFF, *options, f"{base}...HEAD"], capture_output=True, check=True).stdout
        return output.decode("utf-8", errors="surrogateescape")  # two odd names stay two names
    skipped = header_only(diff("--unified=0"))
    return [path for path in diff("--name-only", "-z").split("\0") if path and path not in skipped]


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="surrogateescape")
    for changed in changed_paths(sys.argv[1]):
        print(changed)

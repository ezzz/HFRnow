#!/usr/bin/env python3
"""Switch of the CI's Mac-validated macOS jobs (#1637): the file `.github/mac-ci-workaround`, read from the commit under test.

The workaround is on only when the file holds `on` (trimmed, case-insensitive). An absent file, an unreadable one or any
other content is off (a UTF-8 byte-order mark included: save the file without one). Temporary, operator-switched, never the norm: docs/agents/ORCHESTRATION.md, "Local App run on the Mac".

  scripts/mac_ci_flag.py [.github/mac-ci-workaround]   # prints `workaround=on` or `workaround=off` (a job output line)
"""
import sys
from pathlib import Path

DEFAULT_PATH = ".github/mac-ci-workaround"


def parse(content):
    """`on` or `off` for the content of the flag file (None when the file is absent)."""
    if isinstance(content, bytes):
        try:
            content = content.decode("utf-8")
        except UnicodeDecodeError:
            return "off"
    if content is None:
        return "off"
    return "on" if content.strip().lower() == "on" else "off"


def read_flag(path):
    try:
        return parse(Path(path).read_bytes())
    except OSError:  # absent, a directory, unreadable
        return "off"


def main(argv=None):
    args = sys.argv[1:] if argv is None else argv
    print(f"workaround={read_flag(args[0] if args else DEFAULT_PATH)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

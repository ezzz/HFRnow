#!/usr/bin/env python3
"""No xcodebuild that signs in CI or in a script (LESSONS L75, #27; standard library only).

Agents and CI build without signing: a signed build needs the team account in the maintainer's Xcode, and
`-allowProvisioningUpdates` makes a runner try to reach it. Static text analysis, no Xcode needed. Every finding is
listed with its file and the line where the command starts. Failing:
- an `xcodebuild` call with `-allowProvisioningUpdates` or `-allowProvisioningDeviceRegistration`;
- an `xcodebuild` build, test, archive, analyze, install or build-for-testing call (no action given = build) without
  `CODE_SIGNING_ALLOWED=NO`. The setting counts when it is an argument or a `VAR=x` prefix of the command, a
  `CODE_SIGNING_ALLOWED: NO` key of the `env:` block of the file, of the job or of the step that holds the call, an
  `export CODE_SIGNING_ALLOWED=NO` on an earlier line (in a script or a top-level Makefile line: to the end of the
  file; in a YAML `run:` block or a Makefile recipe line: that block or line, each being a shell of its own; a plain
  unexported variable does not reach xcodebuild), or an `-xcconfig` file of the repository; `=YES` or any other value does not.
Not findings: `-version`, `-showsdks`, `-list`, `-showBuildSettings`, `-resolvePackageDependencies`,
`test-without-building`, `-exportArchive`, and every mention that is not a call (comment, `which xcodebuild`, `echo`).
Scanned: `.sh` `.bash` `.zsh` `.command` files, extensionless files with a sh/bash/zsh shebang, `Makefile`/`*.mk`/
`justfile`, and `.yml`/`.yaml` under `.github/` (workflows and composite actions); not scanned: `.git`, `.harness` (vendored), `node_modules`, `Pods`, `.build`,
`DerivedData`, `build`, Markdown. Line continuations (`\\`), `run: >` blocks, `;` `&&` `||` `|` separators, `sudo`,
`xcrun`, `env`, `timeout` and `VAR=x` prefixes, `$( )`, `( )` and backticks, `if !`, quoted `run:` scalars and
`bash -c '…'` are read. Not read, so not seen: flags that come from a
variable or a `${{ }}` expression, a substitution inside double quotes (`X="$(xcodebuild …)"`), `eval`, a Fastfile; an unusual call that no rule reads can slip through: this
check narrows the failure, it does not replace the review.
Settings, `.harness/config.json` › `xcodebuild_signing` (every key optional):
  `enabled`: false switches the check off; `allow`: [{"path": "<glob from the root>", "reason": "<why, required>"}]
  for a legitimate signed build (a release workflow or script): listed as accepted in the output, never silent.
A project with no xcodebuild call passes: nothing to check.
Usage: xcodebuild-signing.py [--root <repository>] [--config <file>]
Exit codes: 0 no finding; 1 a finding; 2 could not check (missing root, unreadable file, missing or invalid settings;
never reported as OK).
"""
import argparse
import fnmatch
import json
import pathlib
import re
import shlex
import sys

DEFAULT_CONFIG = ".harness/config.json"
SECTION = "xcodebuild_signing"
SKIP_DIRS = {".git", ".harness", "node_modules", "Pods", ".build", "DerivedData", "build"}
SCRIPT_SUFFIXES = {".sh", ".bash", ".zsh", ".command", ".mk"}
SCRIPT_NAMES = {"Makefile", "makefile", "GNUmakefile", "justfile"}
BUILD_ACTIONS = {"build", "test", "archive", "analyze", "install", "build-for-testing"}
OTHER_ACTIONS = {"clean", "installsrc", "installhdrs", "docbuild", "test-without-building"}
NON_BUILD_FLAGS = {"-version", "-showsdks", "-list", "-showBuildSettings", "-resolvePackageDependencies",
                   "-exportArchive", "-help", "-usage", "-checkFirstLaunchStatus", "-runFirstLaunch",
                   "-showBuildSettingsForIndex", "-showTestPlans", "-downloadPlatform", "-exportLocalizations",
                   "-importLocalizations", "-exportNotarizedApp", "-create-xcframework"}
SIGNING_FLAGS = ("-allowProvisioningUpdates", "-allowProvisioningDeviceRegistration")
PREFIXES = {"-", "run:", "sudo", "time", "exec", "env", "xcrun", "arch", "nice", "timeout", "gtimeout", "if", "!", "then", "else", "elif",
            "do", "while", "until", "{", "(", "command", "builtin"}
ASSIGN = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")
DURATION = re.compile(r"^\d+(?:\.\d+)?[smhd]?$")
RUN_KEY = re.compile(r"^\s*(?:-\s+)?run:\s*(.*)$")
SHEBANG = re.compile(rb"^#!.*\b(?:ba|z|da|k)?sh\b")
EXPORT_SETTING = re.compile(r"""^\s*export\s+CODE_SIGNING_ALLOWED\s*[=:]?\s*=?\s*["']?NO["']?\s*(?:\s#.*)?$""", re.IGNORECASE)
KEY_SETTING = re.compile(r"""^\s*CODE_SIGNING_ALLOWED\s*:\s*["']?NO["']?\s*(?:\s#.*)?$""", re.IGNORECASE)
RECIPE_EXPORT = re.compile(r"""^\t.*\bexport\s+CODE_SIGNING_ALLOWED\s*=\s*["']?NO["']?(?:\s*(?:&&|;).*)?$""", re.IGNORECASE)
ENV_KEY = re.compile(r"^(\s*)(?:-\s+)?env:\s*(?:#.*)?$")
XCCONFIG_SETTING = re.compile(r"^\s*CODE_SIGNING_ALLOWED\s*=\s*NO\s*(?://.*)?$", re.IGNORECASE)
FOLDED = re.compile(r"^(\s*)(?:-\s+)?[A-Za-z_-]+:\s*>[+-]?\s*$")


class Unreadable(Exception):
    pass


def scanned(root):
    """Paths (relative, posix) of the files this check reads."""
    for path in sorted(root.rglob("*")):
        rel = path.relative_to(root)
        if any(part in SKIP_DIRS for part in rel.parts[:-1]) or not path.is_file():
            continue
        name = path.name
        if path.suffix == "" and name not in SCRIPT_NAMES and has_shell_shebang(path):
            yield rel.as_posix(), path
            continue
        if (name in SCRIPT_NAMES or path.suffix in SCRIPT_SUFFIXES
                or (path.suffix in (".yml", ".yaml") and rel.parts[0] == ".github")):
            yield rel.as_posix(), path


def has_shell_shebang(path):
    try:
        with path.open("rb") as handle:
            return bool(SHEBANG.match(handle.readline(200)))
    except OSError:
        return False


def logical_lines(text, yaml):
    """[(first line number, text)] with `\\` continuations and, in YAML, `run: >` blocks joined."""
    lines = text.split("\n")
    out, i = [], 0
    while i < len(lines):
        start, line = i + 1, lines[i]
        i += 1
        while line.endswith("\\") and i < len(lines):
            line = line[:-1] + " " + lines[i].strip()
            i += 1
        folded = FOLDED.match(line) if yaml else None
        if folded:
            out.append((start, line))
            indent = len(folded.group(1))
            parts = []
            while i < len(lines) and (not lines[i].strip() or len(lines[i]) - len(lines[i].lstrip()) > indent):
                parts.append(lines[i].strip())
                i += 1
            if parts:
                out.append((start + 1, " ".join(p for p in parts if p)))
            continue
        out.append((start, line))
    return out


def strip_comment(line):
    """The line without its `#` comment (a `#` outside quotes that starts a word)."""
    quote = None
    for i, c in enumerate(line):
        if quote:
            if c == quote:
                quote = None
        elif c in "\"'":
            quote = c
        elif c == "#" and (i == 0 or line[i - 1].isspace()):
            return line[:i]
    return line


def split_commands(line):
    """The commands of a line, split at `;` `&&` `||` `|` `&` outside quotes."""
    parts, buf, quote, i = [], [], None, 0
    while i < len(line):
        c = line[i]
        if quote:
            if c == quote:
                quote = None
        elif c in "\"'":
            quote = c
        elif c in ";|&":
            parts.append("".join(buf))
            buf = []
            if line[i + 1:i + 2] == c:
                i += 1
            i += 1
            continue
        buf.append(c)
        i += 1
    parts.append("".join(buf))
    return [p for p in parts if p.strip()]


def tokens(segment):
    try:
        return shlex.split(segment)
    except ValueError:
        return segment.split()


def run_scalar(line):
    """The command of a YAML `run: <scalar>` line (quotes removed), else the line itself."""
    m = RUN_KEY.match(line)
    if not m:
        return line
    rest = m.group(1).strip()
    if len(rest) >= 2 and rest[0] in "\"'" and rest[-1] == rest[0]:
        return rest[1:-1]
    return rest


def calls(line, depth=0):
    """The argument lists (`VAR=x` prefixes, then what follows `xcodebuild`) of the calls in one logical line."""
    found = []
    for segment in split_commands(strip_comment(line)):
        words = tokens(re.sub(r"\$\(|[()`]", " ", segment))
        for i, word in enumerate(words):
            if word.rsplit("/", 1)[-1] == "xcodebuild" and all(
                    w in PREFIXES or ASSIGN.match(w) or DURATION.match(w) for w in words[:i]):
                found.append([w for w in words[:i] if ASSIGN.match(w)] + words[i + 1:])
                break
        else:
            for i, word in enumerate(words[:-1]):
                if word == "-c" and depth < 3 and words[0].rsplit("/", 1)[-1] in ("bash", "sh", "zsh"):
                    found.extend(calls(words[i + 1], depth + 1))
    return found


def problem(args, file_setting, root):  # file_setting: the setting is on in the scope of the call
    """Why this call is a finding, or None."""
    for flag in SIGNING_FLAGS:
        if flag in args:
            return f"xcodebuild {flag}: builds in CI and in scripts never sign, drop it and pass CODE_SIGNING_ALLOWED=NO"
    if any(a in NON_BUILD_FLAGS for a in args):
        return None
    actions = [a for a in args if a in BUILD_ACTIONS | OTHER_ACTIONS]
    if actions and not any(a in BUILD_ACTIONS for a in actions):
        return None
    settings = [a.split("=", 1)[1].strip("\"'") for a in args if a.split("=", 1)[0] == "CODE_SIGNING_ALLOWED" and "=" in a]
    if settings:
        if settings[-1].upper() == "NO":
            return None
        return f"xcodebuild with CODE_SIGNING_ALLOWED={settings[-1]}: builds in CI and in scripts never sign, use CODE_SIGNING_ALLOWED=NO"
    if file_setting or xcconfig_says_no(args, root):
        return None
    action = actions[0] if actions else "build"
    return (f"xcodebuild {action} without CODE_SIGNING_ALLOWED=NO: builds in CI and in scripts never sign "
            "(argument, `CODE_SIGNING_ALLOWED: NO` env key, `export`, or an -xcconfig file)")


def setting_scopes(lines, yaml, make=False):
    """[(first line, last line)] (1-based) where CODE_SIGNING_ALLOWED=NO is set outside the command: from an `export`
    line to the end of the file, and, in YAML, the scope (file, job or step) of an `env:` block that sets it."""
    scopes = []
    for n, line in enumerate(lines, 1):
        if not (EXPORT_SETTING.match(line) or (make and RECIPE_EXPORT.match(line))):
            continue
        if make and line.startswith("\t"):
            scopes.append((n, n))  # a Makefile recipe line is a shell of its own
        elif yaml:  # the `run:` block that holds it: until a line indented less
            ind = len(line) - len(line.lstrip())
            end = n
            while end < len(lines) and (not lines[end].strip() or len(lines[end]) - len(lines[end].lstrip()) >= ind):
                end += 1
            scopes.append((n, end))
        else:
            scopes.append((n, len(lines)))
    if not yaml:
        return scopes

    def indent(line):
        return len(line) - len(line.lstrip())

    def code(n):
        return lines[n - 1].strip() and not lines[n - 1].lstrip().startswith("#")

    for n, line in enumerate(lines, 1):
        m = ENV_KEY.match(line)
        if not m:
            continue
        i = len(m.group(1)) + (2 if line.lstrip().startswith("-") else 0)
        end, found = n, False
        while end < len(lines) and (not code(end + 1) or indent(lines[end]) > i):
            end += 1
            found = found or bool(KEY_SETTING.match(lines[end - 1]))
        if not found:
            continue
        parent = n if line.lstrip().startswith("-") else next(
            (k for k in range(n - 1, 0, -1) if code(k) and indent(lines[k - 1]) < i), None)
        if parent is None:
            scopes.append((1, len(lines)))
            continue
        p = indent(lines[parent - 1])
        last = parent
        while last < len(lines) and (not code(last + 1) or indent(lines[last]) > p):
            last += 1
        scopes.append((parent, last))
    return scopes


def xcconfig_says_no(args, root):
    for i, arg in enumerate(args[:-1]):
        if arg == "-xcconfig":
            path = root / args[i + 1]
            try:
                if path.is_file() and any(XCCONFIG_SETTING.match(l) for l in path.read_text(encoding="utf-8-sig").split("\n")):
                    return True
            except (OSError, UnicodeDecodeError):
                return False
    return False


def load_settings(path):
    """(enabled, [(glob, reason)]) from the config, or ValueError."""
    if not path.is_file():
        return True, []
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ValueError(f"{path.name} unreadable: {exc}") from exc
    section = config.get(SECTION, {}) if isinstance(config, dict) else None
    if not isinstance(section, dict):
        raise ValueError(f"`{SECTION}` is not an object")
    enabled = section.get("enabled", True)
    if not isinstance(enabled, bool):
        raise ValueError(f"`{SECTION}.enabled` is not true or false")
    entries = section.get("allow", [])
    if not isinstance(entries, list):
        raise ValueError(f"`{SECTION}.allow` is not a list")
    allow = []
    for entry in entries:
        if not isinstance(entry, dict) or not isinstance(entry.get("path"), str) or not entry["path"].strip():
            raise ValueError(f'`{SECTION}.allow` entry without a "path": {entry!r}')
        reason = entry.get("reason")
        if not isinstance(reason, str) or not reason.strip():
            raise ValueError(f"`{SECTION}.allow` '{entry['path']}' gives no reason")
        allow.append((entry["path"].strip(), reason.strip()))
    return enabled, allow


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=".", help="repository root (default: current folder)")
    parser.add_argument("--config", help=f"settings file (default: {DEFAULT_CONFIG} under the root)")
    args = parser.parse_args(argv)
    root = pathlib.Path(args.root)
    if not root.is_dir():
        print(f"could not check: the root {args.root} is not a folder")
        return 2
    config_path = pathlib.Path(args.config) if args.config else root / DEFAULT_CONFIG
    if args.config and not config_path.is_file():
        print(f"could not check: the settings file {args.config} does not exist")
        return 2
    try:
        enabled, allow = load_settings(config_path)
    except ValueError as exc:
        print(f"could not check: {config_path.name} › {SECTION}: {exc}")
        return 2
    if not enabled:
        print(f"xcodebuild-signing: nothing checked, switched off ({DEFAULT_CONFIG} › {SECTION}.enabled is false)")
        return 0
    findings, accepted, unreadable, calls_seen = [], [], [], 0
    for rel, path in scanned(root):
        try:
            text = path.read_text(encoding="utf-8-sig")
        except (OSError, UnicodeDecodeError) as exc:
            unreadable.append(f"could not check {rel}: {exc}")
            continue
        if "xcodebuild" not in text:
            continue
        yaml = path.suffix in (".yml", ".yaml")
        scopes = setting_scopes(text.split("\n"), yaml, path.name in SCRIPT_NAMES or path.suffix == ".mk")
        reason = next((why for glob, why in allow if fnmatch.fnmatchcase(rel, glob)), None)
        for number, line in logical_lines(text, yaml):
            for call in calls(run_scalar(line) if yaml else line):
                calls_seen += 1
                why = problem(call, any(a <= number <= b for a, b in scopes), root)
                if why is None:
                    continue
                if reason is not None:
                    accepted.append(f"accepted: {rel}:{number}: {why.split(':')[0]} ({reason})")
                else:
                    findings.append(f"{rel}:{number}: {why}")
    for line in findings + unreadable + accepted:
        print(line)
    if findings:
        print(f"xcodebuild-signing: {len(findings)} xcodebuild call(s) that sign or may sign (LESSONS L75); a legitimate "
              f"signed build goes in {DEFAULT_CONFIG} › {SECTION}.allow with a reason")
        return 1
    if unreadable:
        print(f"xcodebuild-signing: {len(unreadable)} file(s) could not be read: the check did not pass")
        return 2
    if calls_seen == 0:
        print("xcodebuild-signing: OK, no xcodebuild call found")
    else:
        print(f"xcodebuild-signing: OK, {calls_seen} xcodebuild call(s), none signs")
    return 0


if __name__ == "__main__":
    sys.exit(main())

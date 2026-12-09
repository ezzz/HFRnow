#!/usr/bin/env python3
"""The cloud setup script installs the versions the CI pins (LESSONS L59, #128; standard library only).

A cloud session that builds or lints with another version than the CI passes locally and fails in CI, or the
reverse. Checked, every finding listed:
- each version the setup script pins (default `scripts/cloud-setup.sh`), read from a `<TOOL>_VERSION=<value>` shell
  assignment (`export`, quotes and a `${VAR:-<value>}` default understood), equals the one the workflows of
  `.github/workflows/` pin for that tool, read from a `<tool>-version:` or `<TOOL>_VERSION:` key (`swift-version`
  and `SWIFT_VERSION` are both the tool `swift`); versions are compared as written, only a leading `v` is ignored
  (`1.22` is not `1.22.0`: pin the same text on both sides); two CI pins that disagree also fail;
- a pin the reader cannot take (computed value, `${{ }}` expression, matrix list, block value), or a tool the CI does
  not show (composite actions under `.github/actions/` are not read), answers "could not check", never OK. Only the setup script's pins are compared: a version the CI pins
  for a tool the cloud does not install is not this check's business.
Settings, `.harness/config.json` › `toolchain_parity` (every key optional):
  `setup_script` (path from the root; "" switches the check off); `tools`: [{"name": "<tool>", "setup": "<regex>",
  "ci": "<regex>"}], each regex with exactly one group (the version), read where the pin is not a `_VERSION`
  assignment or key, e.g. `"ci": "container: swift:([0-9.]+)"` (searched in every workflow, replaces the automatic
  reading for that side); `ignore`: [{"name": "<tool>", "reason": "<why, required>"}] for a tool the CI does not use.
Usage: toolchain-parity.py [--root <repository>] [--dir <folder>] [--config <file>]
Exit codes: 0 same versions (or no setup script: nothing checked); 1 a version differs; 2 could not check a pin,
the setup script or the settings (never reported as OK).
"""
import argparse
import json
import pathlib
import re
import sys

DEFAULT_DIR = ".github/workflows"
DEFAULT_CONFIG = ".harness/config.json"
DEFAULT_SETUP = "scripts/cloud-setup.sh"
SECTION = "toolchain_parity"
SHELL_PIN = re.compile(
    r"^\s*(?:(?:export|readonly|local|declare(?:\s+-[A-Za-z]+)*)\s+)?([A-Za-z][A-Za-z0-9_]*?)_VERSION=(.*)$")
SHELL_DEFAULT = re.compile(r"^\$\{[A-Za-z_][A-Za-z0-9_]*:?-([^${}`]*)\}$")
YAML_PIN = re.compile(r"""^\s*(?:-\s+)?["']?([A-Za-z][A-Za-z0-9_-]*?)[-_][Vv][Ee][Rr][Ss][Ii][Oo][Nn]["']?\s*:(?:\s+(.*))?$""")


def tool_name(raw):
    return raw.strip().lower().replace("-", "_")


def version(value):
    """The version as compared: stripped, a leading `v` before a digit removed."""
    value = value.strip()
    return value[1:] if re.match(r"^[vV]\d", value) else value


def shell_value(rest):
    """The value of a shell assignment, or None when it is computed (substitution, variable, empty)."""
    rest = rest.strip()
    if rest[:1] in ('"', "'"):
        m = re.match(r'"([^"]*)"' if rest[0] == '"' else r"'([^']*)'", rest)
        if not m:
            return None
        value = m.group(1)
    else:
        value = re.split(r"[\s;#]", rest, maxsplit=1)[0]
    m = SHELL_DEFAULT.match(value)
    if m:
        value = m.group(1).strip("\"'")
    if not value or any(c in value for c in "$`()\\&|<>"):
        return None
    return value


def yaml_value(rest):
    """The value of a `key: value` YAML line, or None when it is not a plain version (expression, list, block…)."""
    rest = (rest or "").strip()
    if rest.startswith('"'):
        m = re.match(r'"([^"]*)"', rest)
        value = m.group(1) if m else ""
    elif rest.startswith("'"):
        m = re.match(r"'([^']*)'", rest)
        value = m.group(1) if m else ""
    else:
        value = re.split(r"\s#", rest, maxsplit=1)[0].strip()
    if not value or value[0] in "[{|>&*#" or "${{" in value or " " in value:
        return None
    return value


def code_lines(text):
    """(line number, line) of the lines that are not blank or comments."""
    for number, line in enumerate(text.split("\n"), 1):
        if line.strip() and not line.lstrip().startswith("#"):
            yield number, line


def auto_pins(text, pattern, read):
    """{tool: [(line, value or None)]} read with the automatic pattern."""
    pins = {}
    for number, line in code_lines(text):
        m = pattern.match(line)
        if m:
            pins.setdefault(tool_name(m.group(1)), []).append((number, read(m.group(2) or "")))
    return pins


def declared_pins(text, regex):
    """[(line, value)] of every match of a declared pattern (comment lines skipped)."""
    found = []
    for number, line in code_lines(text):
        for m in regex.finditer(line):
            found.append((number, m.group(1) or None))  # an empty or unmatched group is unreadable
    return found


def load_settings(path):
    """(setup_script or None, {tool: {"setup": regex, "ci": regex}}, {tool: reason}) from the config, or ValueError."""
    if not path.is_file():
        return None, {}, {}
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ValueError(f"{path.name} unreadable: {exc}") from exc
    section = config.get(SECTION, {}) if isinstance(config, dict) else None
    if not isinstance(section, dict):
        raise ValueError(f"`{SECTION}` is not an object")
    setup = section.get("setup_script")
    if setup is not None and not isinstance(setup, str):
        raise ValueError(f"`{SECTION}.setup_script` is not a string")
    tools = {}
    entries = section.get("tools", [])
    if not isinstance(entries, list):
        raise ValueError(f"`{SECTION}.tools` is not a list")
    for entry in entries:
        if not isinstance(entry, dict) or not isinstance(entry.get("name"), str) or not entry["name"].strip():
            raise ValueError(f'`{SECTION}.tools` entry without a "name": {entry!r}')
        name = tool_name(entry["name"])
        patterns = {}
        for side in ("setup", "ci"):
            if side not in entry:
                continue
            if not isinstance(entry[side], str):
                raise ValueError(f"`{SECTION}.tools` '{name}': `{side}` is not a string")
            try:
                regex = re.compile(entry[side])
            except re.error as exc:
                raise ValueError(f"`{SECTION}.tools` '{name}': `{side}` is not a valid regex ({exc})") from exc
            if regex.groups != 1:
                raise ValueError(f"`{SECTION}.tools` '{name}': `{side}` needs exactly one group (the version)")
            patterns[side] = regex
        if not patterns:
            raise ValueError(f'`{SECTION}.tools` \'{name}\' declares neither "setup" nor "ci"')
        tools[name] = patterns
    ignore = {}
    entries = section.get("ignore", [])
    if not isinstance(entries, list):
        raise ValueError(f"`{SECTION}.ignore` is not a list")
    for entry in entries:
        if not isinstance(entry, dict) or not isinstance(entry.get("name"), str) or not entry["name"].strip():
            raise ValueError(f'`{SECTION}.ignore` entry without a "name": {entry!r}')
        reason = entry.get("reason")
        if not isinstance(reason, str) or not reason.strip():
            raise ValueError(f"`{SECTION}.ignore` '{entry['name']}' gives no reason")
        ignore[tool_name(entry["name"])] = reason.strip()
    return setup, tools, ignore


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=".", help="repository root (default: current folder)")
    parser.add_argument("--dir", default=DEFAULT_DIR, help=f"workflow folder under the root (default: {DEFAULT_DIR})")
    parser.add_argument("--config", help=f"settings file (default: {DEFAULT_CONFIG} under the root)")
    args = parser.parse_args(argv)
    root = pathlib.Path(args.root)
    try:
        configured, declared, ignore = load_settings(pathlib.Path(args.config) if args.config else root / DEFAULT_CONFIG)
    except ValueError as exc:
        print(f"could not check: {DEFAULT_CONFIG} › {SECTION}: {exc}")
        return 2
    if configured == "":
        print(f"toolchain-parity: nothing checked, switched off ({DEFAULT_CONFIG} › {SECTION}.setup_script is empty)")
        return 0
    setup_rel = configured or DEFAULT_SETUP
    setup_path = root / setup_rel
    if not setup_path.is_file():
        if configured is None:
            print(f"toolchain-parity: nothing checked, no cloud setup script at {setup_rel}")
            return 0
        print(f"could not check: the setup script {setup_rel} ({DEFAULT_CONFIG} › {SECTION}.setup_script) does not exist")
        return 2
    try:
        setup_text = setup_path.read_text(encoding="utf-8-sig")
    except (OSError, UnicodeDecodeError) as exc:
        print(f"could not check: {setup_rel}: {exc}")
        return 2
    folder = root / args.dir
    rel_dir = pathlib.PurePosixPath(args.dir)
    workflows, unchecked = [], []
    if folder.is_dir():
        for path in sorted(p for p in folder.iterdir() if p.is_file() and p.suffix in (".yml", ".yaml")):
            try:
                workflows.append((str(rel_dir / path.name), path.read_text(encoding="utf-8-sig")))
            except (OSError, UnicodeDecodeError) as exc:
                unchecked.append(f"could not check {rel_dir / path.name}: {exc}")

    setup_pins = auto_pins(setup_text, SHELL_PIN, shell_value)
    ci_auto = {}
    for where, text in workflows:
        for tool, pins in auto_pins(text, YAML_PIN, yaml_value).items():
            ci_auto.setdefault(tool, []).extend((f"{where}:{line}", value) for line, value in pins)
    for tool, patterns in declared.items():
        if "setup" in patterns:
            setup_pins[tool] = declared_pins(setup_text, patterns["setup"])
        else:
            setup_pins.setdefault(tool, [])
        if "ci" in patterns:
            ci_auto[tool] = [(f"{where}:{line}", value)
                             for where, text in workflows for line, value in declared_pins(text, patterns["ci"])]

    errors, checked, accepted = [], [], []
    tools = sorted(setup_pins)
    if not tools:
        unchecked.append(
            f"could not check {setup_rel}: no `<TOOL>_VERSION=` pin read; declare the pins in "
            f"{DEFAULT_CONFIG} › {SECTION}.tools, or switch the check off with an empty setup_script")
    for tool in tools:
        if tool in ignore:
            accepted.append(f"accepted: {tool} not compared ({ignore[tool]})")
            continue
        hint = f"declare a pattern in {DEFAULT_CONFIG} › {SECTION}.tools, or ignore '{tool}' there with a reason"
        pins = setup_pins[tool]
        if not pins:
            unchecked.append(f"could not check {tool}: its pattern finds no version in {setup_rel}")
            continue
        if any(value is None for _, value in pins):
            line = next(line for line, value in pins if value is None)
            unchecked.append(f"could not check {setup_rel}:{line}: {tool} version is computed, not written: {hint}")
            continue
        setup_versions = {version(value) for _, value in pins}
        if len(setup_versions) > 1:
            unchecked.append(f"could not check {tool}: {setup_rel} pins it twice with different values "
                             f"({', '.join(sorted(setup_versions))})")
            continue
        wanted, setup_line = version(pins[0][1]), pins[0][0]
        ci = ci_auto.get(tool, [])
        if not ci:
            unchecked.append(f"could not check {setup_rel}:{setup_line}: {tool} {wanted} has no pin in {rel_dir}/: {hint}")
            continue
        unreadable = [where for where, value in ci if value is None]
        if unreadable:
            unchecked.append(f"could not check {tool}: {', '.join(unreadable)} is not a plain version "
                             f"(expression, matrix list or block value): {hint}")
            continue
        different = [(where, version(value)) for where, value in ci if version(value) != wanted]
        if different:
            listed = ", ".join(f"{value} ({where})" for where, value in different)
            errors.append(f"{setup_rel}:{setup_line}: {tool} {wanted} in the setup script, {listed} in the CI: "
                          f"install the CI's version in the cloud (and the CI pins one version)")
            continue
        checked.append(f"{tool} {wanted}")
    for line in errors + unchecked + accepted:
        print(line)
    if errors:
        print(f"toolchain-parity: {len(errors)} version(s) differ between {setup_rel} and {rel_dir}/")
        return 1
    if unchecked:
        print(f"toolchain-parity: {len(unchecked)} pin(s) could not be checked: the check did not pass")
        return 2
    print(f"toolchain-parity: OK, {setup_rel} pins the CI's versions: {', '.join(checked) or 'none compared'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

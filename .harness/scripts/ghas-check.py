#!/usr/bin/env python3
"""A private repository must not call GitHub Advanced Security actions without the licence (LESSONS L52; standard library only).

`github/codeql-action/*` (code scanning) and `actions/dependency-review-action` need a licence on a private or internal
repository (that the job then fails on every run without it is field experience, LESSONS L52, #129; no page below
describes the failure). GitHub's documentation, read on 2026-12-02:
- "To run the feature on your private or internal repositories, you must purchase the relevant GitHub Advanced Security
  product." (About GitHub Advanced Security, https://docs.github.com/en/get-started/learning-about-github/about-github-advanced-security);
  code scanning and dependency review are "Available for public repositories by default"
  (https://docs.github.com/en/code-security/getting-started/github-security-features);
- "If you want to use code scanning on private repositories, you need a GitHub Code Security license."
  (https://docs.github.com/en/code-security/code-scanning/introduction-to-code-scanning/about-code-scanning);
- the action's README: public repositories, or private ones "provided the organization has a GitHub Advanced
  Security license" (https://github.com/actions/dependency-review-action).
The documentation names the licence differently from page to page (Advanced Security, Code Security): `licensed`
below means the one covering code scanning and dependency review is bought. The check cannot read the licence.
Checked: every `uses:` of the workflow folder (default `.github/workflows`, which also covers the local actions of
`.github/actions/**/action.y*ml`; comments and block scalars skipped, a multi-line quoted scalar is not)
that names one of these actions; each is a finding when the repository is private or internal and not declared licensed.
Visibility: `--visibility public|private|internal`, else the `REPO_VISIBILITY` environment variable (the workflow
passes `github.event.repository.visibility`), else, only when an affected action is found, `gh api
repos/$GITHUB_REPOSITORY` (`GH_TOKEN`; a `schedule` event has no repository payload). Unknown while such an action is used: "could not check", never OK.
Settings, `.harness/config.json` › `ghas` (optional): `licensed` (true: the licence is bought, nothing reported;
default false). Switch the step off in `docs-security.yml` with the input `ghas: false`.
Usage: ghas-check.py [--root <repository>] [--dir <folder>] [--config <file>] [--visibility <value>]
Exit codes: 0 nothing to report; 1 an affected action in a private repository without the switch; 2 could not check
(unknown visibility, unreadable settings or file).
"""
import argparse
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

DEFAULT_DIR = ".github/workflows"
DEFAULT_CONFIG = ".harness/config.json"
VISIBILITIES = ("public", "private", "internal")
ACTION = r"""\s*:\s*["']?(github/codeql-action(?:/[\w./-]*)?|actions/dependency-review-action)@"""
KEY = r"""["']?uses["']?"""
# `uses:` as a block key (after the step's `- `), or inside a flow mapping (`{name: x, uses: …}`); quotes and spaces
# around the key are read. A `uses:` inside a quoted `run:` value is neither.
USES = re.compile(r"^\s*(?:-\s+)?(?:\{\s*)?" + KEY + ACTION, re.IGNORECASE)
FLOW_USES = re.compile(r"[{,]\s*" + KEY + ACTION, re.IGNORECASE)
FLOW_STEP = re.compile(r"^\s*(?:-\s+|[\w-]+:\s*\[\s*)?\{")  # the line itself is a flow mapping
BLOCK_OPEN = re.compile(r"(?::|^\s*-)\s*[|>][-+0-9]*\s*(?:#.*)?$")


def find_uses(text):
    """[(line number, action)] of the affected `uses:` lines of one workflow file."""
    found, block = [], None
    for number, line in enumerate(text.splitlines(), 1):
        indent = len(line) - len(line.lstrip(" "))
        if block is not None:
            if not line.strip() or indent > block:
                continue
            block = None
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if BLOCK_OPEN.search(line.split(" #", 1)[0] if " #" in line else line):
            block = indent
            continue
        m = USES.match(line) or (FLOW_USES.search(line) if FLOW_STEP.match(line) else None)
        if m:
            found.append((number, m.group(1)))
    return found


def load_licensed(path):
    """`ghas.licensed` of the config file (absent: False), or ValueError."""
    if not path.is_file():
        return False
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ValueError(f"{path.name} unreadable: {exc}") from exc
    section = config.get("ghas", {}) if isinstance(config, dict) else None
    if not isinstance(section, dict):
        raise ValueError("`ghas` is not an object")
    licensed = section.get("licensed", False)
    if not isinstance(licensed, bool):
        raise ValueError(f"`ghas.licensed` is not true or false ({licensed!r})")
    return licensed


def api_visibility():
    """The repository's visibility from the GitHub API (`$GITHUB_REPOSITORY`, `$GH_TOKEN`), or "" when unavailable.
    A `schedule` event has no repository payload, so the workflow's expression is empty there."""
    repo, gh = os.environ.get("GITHUB_REPOSITORY", ""), shutil.which("gh")
    if not repo or not gh:
        return ""
    try:
        run = subprocess.run([gh, "api", f"repos/{repo}", "--jq", ".visibility"], capture_output=True, text=True,
                             timeout=30, check=False)
    except (OSError, subprocess.SubprocessError):
        return ""
    value = run.stdout.strip().lower()
    return value if run.returncode == 0 and value in VISIBILITIES else ""


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", default=".", help="repository root (default: current folder)")
    parser.add_argument("--dir", default=DEFAULT_DIR, help=f"workflow folder under the root (default: {DEFAULT_DIR})")
    parser.add_argument("--config", help=f"settings file (default: {DEFAULT_CONFIG} under the root)")
    parser.add_argument("--visibility", help="public, private or internal (default: $REPO_VISIBILITY)")
    args = parser.parse_args(argv)
    root = pathlib.Path(args.root)
    folder = root / args.dir
    rel_dir = pathlib.PurePosixPath(args.dir)
    visibility = (args.visibility or os.environ.get("REPO_VISIBILITY", "")).strip().lower()
    if visibility and visibility not in VISIBILITIES:
        print(f"could not check: visibility {visibility!r} is not one of {', '.join(VISIBILITIES)}")
        return 2
    try:
        licensed = load_licensed(pathlib.Path(args.config) if args.config else root / DEFAULT_CONFIG)
    except ValueError as exc:
        print(f"could not check: {exc}")
        return 2
    if not folder.is_dir():
        print(f"ghas-check: nothing checked, no {rel_dir}/ folder")
        return 0
    hits, unchecked = [], []
    files = [(rel_dir / p.name, p) for p in sorted(folder.iterdir()) if p.is_file() and p.suffix in (".yml", ".yaml")]
    actions = root / ".github" / "actions"
    if args.dir == DEFAULT_DIR and actions.is_dir():
        files += [(pathlib.PurePosixPath(p.relative_to(root).as_posix()), p)
                  for p in sorted(actions.rglob("action.y*ml")) if p.is_file()]
    for rel, path in files:
        try:
            for number, action in find_uses(path.read_text(encoding="utf-8")):
                hits.append(f"{rel}:{number}: {action}")
        except (OSError, UnicodeDecodeError) as exc:
            unchecked.append(f"could not check {rel}: {exc}")
    for line in unchecked:
        print(line)
    if unchecked:
        print(f"ghas-check: {len(unchecked)} file(s) could not be checked in {rel_dir}/: the check did not pass")
        return 2
    if not hits:
        print(f"ghas-check: OK, no GitHub Advanced Security action in {rel_dir}/")
        return 0
    if licensed:
        print(f"ghas-check: OK, {len(hits)} GitHub Advanced Security action(s) in {rel_dir}/, repository declared licensed "
              f"({DEFAULT_CONFIG} › ghas.licensed)")
        return 0
    visibility = visibility or api_visibility()
    if not visibility:
        print("could not check: the repository visibility is unknown (pass --visibility or set REPO_VISIBILITY) "
              f"and {len(hits)} GitHub Advanced Security action(s) are used:")
        for line in hits:
            print(f"  {line}")
        return 2
    if visibility == "public":
        print(f"ghas-check: OK, public repository, {len(hits)} GitHub Advanced Security action(s) need no licence")
        return 0
    for line in hits:
        print(f"{line} needs a GitHub Advanced Security / Code Security licence on a {visibility} "
              "repository")
    print(f"ghas-check: {len(hits)} finding(s) in {rel_dir}/: remove the action (Semgrep, Trivy, gitleaks, zizmor and "
          f"actionlint cover the ground without the licence), or set `{{\"ghas\": {{\"licensed\": true}}}}` in "
          f"{DEFAULT_CONFIG} if the licence is bought, or switch the step off (docs-security.yml, input `ghas: false`)")
    return 1


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Binary delivery artefacts: a release asset plus off-git storage, never in git (BRANCHING-RELEASE.md §Binary
artefacts; standard library only, `gh` for the release API).

  archive-artifact.py <name> <version> [--repo owner/name] [--no-release] [--out DIR] [--] <source>...
    1. builds <name>-<version>.zip, reproducibly: the sources in the order given (a directory adds its files, sorted,
       under its own name), then SHA256SUMS and MANIFEST.json (name, version, order, path, sha256, size of each
       file); next to it <name>-<version>.zip.sha256. A missing source, two files with the same path in the archive
       or a source named like SHA256SUMS / MANIFEST.json: nothing is done.
    2. release: attaches both files to the EXISTING release v<version> (creating a release or a tag is the
       operator's), checks that the release lists them, and only then removes <name>-X.Y.Z.zip(.sha256) from every
       other release, newer ones included (what you archive is what is in production). A failure before that:
       nothing is removed; a removal that fails is reported (exit 1) after the others and the storage copy. Not
       attached, the copy alone counts: an artefact declared `sensitive`, or one not declared `publishable`
       in a public repository (release assets are public there); an unknown visibility counts as public.
    3. storage: copies both files to <root>/<repo name>/<name>/<version>/, root from the environment variable
       HARNESS_ARTIFACT_STORAGE, else `.harness/config.json` › artifacts.storage_root. Unset or unreachable: reported
       "not done", with the command to run on a machine that reaches it (`--no-release`), never skipped silently.
       A version already stored with other content is refused before anything is attached (a version is immutable).
  archive-artifact.py --check
    End-of-lot check (/lot-finish): runs artifacts.production_check once per declared artefact, with ARTIFACT_NAME
    set; exit 0 means the latest release (or stored version) carrying it matches production, 1 it does not.

The artefact must be declared in `.harness/config.json` › artifacts.items (`{"<name>": {"publishable": false,
"sensitive": false}}`). Reading production (a store API, a CMS) is the project's: it passes the checked file list.
The script reads no credential and prints none: `gh` authenticates itself.
Exit codes: 0 done (or nothing declared, for --check); 1 failed, or a mismatch with production; 2 could not check
(--check); 3 the release step done but the storage copy not done; 64 usage error.
"""
import argparse
import hashlib
import json
import os
import pathlib
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import zipfile

EXIT_OK, EXIT_FAILED, EXIT_UNCHECKED, EXIT_PARTIAL, EXIT_USAGE = 0, 1, 2, 3, 64
NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")
VERSION = re.compile(r"^\d+\.\d+\.\d+$")
RESERVED = ("SHA256SUMS", "MANIFEST.json")
STORAGE_ENV = "HARNESS_ARTIFACT_STORAGE"
ZIP_DATE = (1980, 1, 1, 0, 0, 0)  # fixed, so the same files give the same archive and the same checksum


class GitHubError(Exception):
    pass


class Failure(Exception):
    pass


class GhCli:
    """The release API through `gh` (the runner is injectable for the tests)."""

    def __init__(self, runner=None):
        self.run = runner or self._gh

    @staticmethod
    def _gh(args):
        try:
            proc = subprocess.run(["gh", *args], capture_output=True, text=True)
        except OSError as e:
            raise GitHubError(f"gh not runnable: {e}") from None
        if proc.returncode != 0:
            raise GitHubError(f"gh {' '.join(args[:3])}: {proc.stderr.strip()[:300]}")
        return proc.stdout

    def visibility(self, repo):
        return self.run(["api", f"repos/{repo}", "--jq", ".visibility"]).strip()

    def list_releases(self, repo):
        releases, page = [], 1
        while True:
            batch = json.loads(self.run(["api", f"repos/{repo}/releases?per_page=100&page={page}"]) or "[]")
            releases += batch
            if len(batch) < 100:
                return releases
            page += 1

    def upload(self, repo, tag, paths):
        self.run(["release", "upload", tag, *[str(p) for p in paths], "--repo", repo, "--clobber"])

    def delete_asset(self, repo, asset_id):
        self.run(["api", "-X", "DELETE", f"repos/{repo}/releases/assets/{asset_id}"])


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def collect(sources):
    """[(path in the archive, file on disk)] in the order given; a directory adds its files sorted."""
    entries = []
    for source in sources:
        p = pathlib.Path(source)
        if p.is_file():
            entries.append((p.name, p))
        elif p.is_dir():
            for f in sorted(x for x in p.rglob("*") if x.is_file()):
                entries.append((f"{p.name}/{f.relative_to(p).as_posix()}", f))
        else:
            raise Failure(f"source not found: {source}")
    seen = set()
    for arcname, _ in entries:
        if arcname in RESERVED:
            raise Failure(f"{arcname}: name reserved for the archive's own index")
        if arcname in seen:
            raise Failure(f"{arcname}: two sources give the same path in the archive")
        seen.add(arcname)
    return entries


def write_entry(z, arcname, data):
    info = zipfile.ZipInfo(arcname, date_time=ZIP_DATE)
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = 0o644 << 16
    z.writestr(info, data)


def build_archive(name, version, sources, out_dir):
    """Writes <name>-<version>.zip and its .sha256 into out_dir; returns both paths."""
    entries = collect(sources)
    out_dir = pathlib.Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    zip_path = out_dir / f"{name}-{version}.zip"
    files = []
    with zipfile.ZipFile(zip_path, "w") as z:
        for order, (arcname, path) in enumerate(entries, 1):
            data = path.read_bytes()
            write_entry(z, arcname, data)
            files.append({"order": order, "path": arcname, "sha256": hashlib.sha256(data).hexdigest(),
                          "size": len(data)})
        write_entry(z, "SHA256SUMS", "".join(f"{f['sha256']}  {f['path']}\n" for f in files))
        manifest = {"name": name, "version": version, "files": files}
        write_entry(z, "MANIFEST.json", json.dumps(manifest, indent=2) + "\n")
    sum_path = out_dir / f"{zip_path.name}.sha256"
    sum_path.write_text(f"{sha256(zip_path)}  {zip_path.name}\n", encoding="utf-8")
    return zip_path, sum_path


def load_config(cwd):
    path = pathlib.Path(cwd) / ".harness" / "config.json"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {}
    except (OSError, ValueError) as e:
        raise Failure(f"{path}: unreadable ({e})") from None
    artifacts = data.get("artifacts") or {}
    return artifacts if isinstance(artifacts, dict) else {}


def repo_from_url(url):
    m = re.search(r"[/:]([^/:]+)/([^/]+?)(?:\.git)?/?$", url.strip())
    return f"{m.group(1)}/{m.group(2)}" if m else None


def resolve_repo(arg, environ, cwd):
    if arg:
        return arg
    if environ.get("GH_REPO"):
        return environ["GH_REPO"]
    try:
        url = subprocess.run(["git", "-C", str(cwd), "remote", "get-url", "origin"], capture_output=True,
                             text=True).stdout
    except OSError:
        url = ""
    return repo_from_url(url) if url.strip() else None


def storage_dir(artifacts, environ):
    """(directory, None) when the storage root is reachable, else (None, reason)."""
    root = environ.get(STORAGE_ENV) or artifacts.get("storage_root") or ""
    if not root:
        return None, f"storage root unset ({STORAGE_ENV} or .harness/config.json › artifacts.storage_root)"
    root = pathlib.Path(os.path.expanduser(root))
    if not root.is_dir():
        return None, f"storage root {root} unreachable from this machine"
    return root, None


def stored_conflict(dest, zip_path):
    """True when this version is already stored with another archive."""
    existing = dest / zip_path.name
    return existing.is_file() and sha256(existing) != sha256(zip_path)


def copy_to_storage(dest, paths):
    dest.mkdir(parents=True, exist_ok=True)
    for p in paths:
        fd, tmp = tempfile.mkstemp(dir=dest, prefix=".partial-")
        os.close(fd)
        shutil.copyfile(p, tmp)
        os.replace(tmp, dest / p.name)


def release_step(github, repo, name, version, zip_path, sum_path):
    """Attaches, verifies, then removes the artefact from the other releases. Raises Failure before any removal;
    returns the removals that failed (each one is tried, the storage copy still runs)."""
    tag = f"v{version}"
    try:
        releases = github.list_releases(repo)
    except GitHubError as e:
        raise Failure(f"release: could not list the releases ({e}); nothing removed") from None
    if not any(r.get("tag_name") == tag for r in releases):
        raise Failure(f"release: {tag} not found in {repo}; create the release first (tagging is the operator's)")
    try:
        github.upload(repo, tag, [zip_path, sum_path])
        target = next(r for r in github.list_releases(repo) if r.get("tag_name") == tag)
    except (GitHubError, StopIteration) as e:
        raise Failure(f"release: upload to {tag} failed ({e}); nothing removed from the previous release") from None
    listed = {a.get("name"): a.get("size") for a in target.get("assets", [])}
    for p in (zip_path, sum_path):
        if listed.get(p.name) != p.stat().st_size:
            raise Failure(f"release: {p.name} not listed on {tag} after the upload; nothing removed from the "
                          "previous release")
    print(f"release: {zip_path.name} and its .sha256 attached to {tag}")
    leftovers = []
    ours = re.compile(rf"^{re.escape(name)}-\d+\.\d+\.\d+\.zip(?:\.sha256)?$")
    for r in releases:
        if r.get("tag_name") == tag:
            continue
        for a in r.get("assets", []):
            if ours.match(a.get("name", "")):
                try:
                    github.delete_asset(repo, a["id"])
                except GitHubError as e:
                    leftovers.append(f"release: {a['name']} still on {r['tag_name']} ({e}); remove it by hand")
                    continue
                print(f"release: {a['name']} removed from {r['tag_name']}")
    return leftovers


def attach_refusal(github, repo, item):
    """Why the artefact must not be attached to a release, or None."""
    if item.get("sensitive"):
        return "declared sensitive: never in a release"
    if item.get("publishable"):
        return None
    try:
        visibility = github.visibility(repo)
    except GitHubError as e:
        return f"repository visibility unknown ({e}), counted as public, and the artefact is not declared publishable"
    if visibility != "private" and visibility != "internal":
        return "public repository (release assets are public) and the artefact is not declared publishable"
    return None


def archive(args, github, environ, cwd):
    artifacts = load_config(cwd)
    items = artifacts.get("items") or {}
    if not isinstance(items, dict):
        print("archive-artifact: .harness/config.json › artifacts.items must be an object {\"<name>\": {…}}",
              file=sys.stderr)
        return EXIT_USAGE
    if args.name not in items:
        print(f"archive-artifact: {args.name} is not declared in .harness/config.json › artifacts.items",
              file=sys.stderr)
        return EXIT_USAGE
    item = items[args.name] or {}
    repo = resolve_repo(args.repo, environ, cwd)
    if not repo or "/" not in repo:
        print("archive-artifact: repository unknown: pass --repo owner/name", file=sys.stderr)
        return EXIT_USAGE
    with tempfile.TemporaryDirectory() as tmp:
        zip_path, sum_path = build_archive(args.name, args.version, args.sources, args.out or tmp)
        print(f"built: {zip_path.name} ({sha256(zip_path)})")
        root, unreachable = storage_dir(artifacts, environ)
        dest = root / repo.split("/", 1)[1] / args.name / args.version if root else None
        if dest and stored_conflict(dest, zip_path):
            raise Failure(f"storage: {dest / zip_path.name} already holds another archive for this version; "
                          "nothing done (a version is immutable: archive a new version)")
        released, leftovers = False, []
        if args.no_release:
            print("release: skipped (--no-release)")
        else:
            refusal = attach_refusal(github, repo, item)
            if refusal:
                print(f"release: refused, {refusal}; private storage only")
            else:
                leftovers = release_step(github, repo, args.name, args.version, zip_path, sum_path)
                released = True
        code = EXIT_OK
        if dest:
            copy_to_storage(dest, [zip_path, sum_path])
            print(f"storage: copied to {dest}")
        else:
            code = handoff(args, repo, unreachable, released)
        for line in leftovers:
            print(f"archive-artifact: {line}", file=sys.stderr)
        return EXIT_FAILED if leftovers else code


def handoff(args, repo, unreachable, released):
    rerun = shlex.join(["python3", ".harness/scripts/archive-artifact.py", args.name, args.version, "--repo", repo,
                        "--no-release", "--", *args.sources])
    print(f"storage: not done, {unreachable}. Run on a machine that reaches the storage (MAC-HANDOFF.md), "
          f"with the same files (the build is reproducible): {rerun}")
    if released:
        return EXIT_PARTIAL
    print("archive-artifact: neither attached nor stored", file=sys.stderr)
    return EXIT_FAILED


def check(environ, cwd):
    artifacts = load_config(cwd)
    items = artifacts.get("items") or {}
    if not items:
        print("artefacts: no artefact declared (.harness/config.json › artifacts.items): skipped")
        return EXIT_OK
    command = artifacts.get("production_check") or ""
    if not command:
        print("artefacts: could not check, no artifacts.production_check in .harness/config.json")
        return EXIT_UNCHECKED
    mismatch = unchecked = False
    if not isinstance(items, dict):
        print("artefacts: could not check, artifacts.items must be an object")
        return EXIT_UNCHECKED
    for name in sorted(items):
        code = subprocess.run(command, shell=True, cwd=cwd, env={**os.environ, **environ, "ARTIFACT_NAME": name}
                              ).returncode
        if code == 0:
            print(f"artefacts: {name} matches production")
        elif code == 1:
            mismatch = True
            print(f"artefacts: {name} does NOT match production: rebuild it, archive-artifact.py <name> <version> …")
        else:
            unchecked = True
            print(f"artefacts: {name} could not check (production_check exit {code})")
    return EXIT_FAILED if mismatch else EXIT_UNCHECKED if unchecked else EXIT_OK


def parse(argv):
    if argv[:1] == ["--check"]:
        return None
    p = argparse.ArgumentParser(prog="archive-artifact.py", description=__doc__.split("\n\n", 1)[0])
    p.add_argument("name")
    p.add_argument("version")
    p.add_argument("sources", nargs="+")
    p.add_argument("--repo", help="owner/name (default: GH_REPO, then the origin remote)")
    p.add_argument("--no-release", action="store_true", help="storage copy only (the handoff after a 'not done')")
    p.add_argument("--out", help="keep the built files in this directory (default: a temporary one)")
    args = p.parse_args(argv)
    if not NAME.match(args.name):
        p.error(f"invalid artefact name: {args.name}")
    if not VERSION.match(args.version):
        p.error(f"version must be X.Y.Z: {args.version}")
    return args


def main(argv=None, github=None, environ=None, cwd=None):
    argv = sys.argv[1:] if argv is None else argv
    environ = os.environ if environ is None else environ
    cwd = cwd or os.getcwd()
    try:
        args = parse(argv)
    except SystemExit as e:
        return EXIT_OK if e.code == 0 else EXIT_USAGE
    try:
        if args is None:
            return check(environ, cwd)
        return archive(args, github or GhCli(), environ, cwd)
    except Failure as e:
        print(f"archive-artifact: {e}", file=sys.stderr)
        return EXIT_FAILED


if __name__ == "__main__":
    sys.exit(main())

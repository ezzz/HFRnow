"""Rules of scripts/mac-ci.sh (#1623), run end to end against stub tools.

Each test builds a throwaway repository whose "origin" is a local bare repository holding dev-swift and the PR's
refs/pull/<n>/head, with a fake App/Config/Secrets.xcconfig in the main checkout. Stub `gh`, `xcodebuild` and `xcrun`
come first on PATH: they log their arguments, answer from a JSON file and never contact GitHub or Apple. Runs on
Linux (the CI "Pre-commit" job) as on a Mac: the load check is skipped with --ignore-load.
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
SCRIPT = ROOT / "scripts/mac-ci.sh"
SECRET = "KEY_VALUE_THAT_MUST_NEVER_BE_PRINTED_42"
PR = "7"

GH = r"""#!/bin/bash
printf 'gh %s\n' "$*" >>"$STUB_LOG"
if [ "$1 $2" = "pr view" ]; then
  field=""; while [ $# -gt 0 ]; do [ "$1" = "--json" ] && field="$2"; shift; done
  if [ "$field" = headRefOid ]; then
    n=$(( $(cat "$STUB_DIR/head-calls" 2>/dev/null || echo 0) + 1 )); echo "$n" >"$STUB_DIR/head-calls"
    if [ -n "${STUB_HEAD_LATER:-}" ] && [ "$n" -gt 1 ]; then echo "$STUB_HEAD_LATER"; exit 0; fi
  fi
  python3 -c 'import json, sys; v = json.load(open(sys.argv[1]))[sys.argv[2]]; print(str(v).lower() if isinstance(v, bool) else v)' "$STUB_DIR/pr.json" "$field"
  exit 0
fi
if [ "$1 $2" = "pr comment" ]; then
  while [ $# -gt 0 ]; do [ "$1" = "--body" ] && printf '%s' "$2" >"$STUB_DIR/comment.txt"; shift; done
  exit 0
fi
exit 1
"""

XCODEBUILD = r"""#!/bin/bash
printf 'xcodebuild %s\n' "$*" >>"$STUB_LOG"
if [ "$1" = "-version" ]; then echo "Xcode 27.2"; echo "Build version 27B52"; exit 0; fi
# The real build reads the keys file from the worktree: record that it is there, never its content.
[ -f App/Config/Secrets.xcconfig ] && echo "keys-present $(pwd)" >>"$STUB_LOG"
rb=""; release=0
while [ $# -gt 0 ]; do
  case "$1" in -resultBundlePath) rb="$2"; shift 2 ;; Release) release=1; shift ;; *) shift ;; esac
done
if [ "$release" = 1 ]; then exit "${STUB_RELEASE_RC:-0}"; fi
[ -n "$rb" ] && mkdir -p "$rb"
exit "${STUB_TEST_RC:-0}"
"""

XCRUN = r"""#!/bin/bash
printf 'xcrun %s\n' "$*" >>"$STUB_LOG"
case "$1 $2" in
  "simctl list")
    cat <<'EOF'
{"devices": {
  "com.apple.CoreSimulator.SimRuntime.iOS-26-4": [{"name": "iPhone 16", "deviceTypeIdentifier": "type.old", "udid": "OLD"}],
  "com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4": [{"name": "iPhone 19", "deviceTypeIdentifier": "type.variant", "udid": "VAR"}],
  "com.apple.CoreSimulator.SimRuntime.iOS-27-0": [{"name": "iPhone 17", "deviceTypeIdentifier": "type.27-0", "udid": "A"}],
  "com.apple.CoreSimulator.SimRuntime.iOS-27-2": [{"name": "iPad Pro", "deviceTypeIdentifier": "type.pad", "udid": "B"},
                                                 {"name": "iPhone 17 Pro", "deviceTypeIdentifier": "type.17pro", "udid": "C"}]
}}
EOF
    ;;
  "simctl create") echo "NEW-SIM-UDID" ;;
  "simctl delete") ;;
  "xcresulttool get")
    if [ "$4" = summary ]; then cat "$STUB_DIR/summary.json"; else cat "$STUB_DIR/tests.json"; fi ;;
  *) exit 1 ;;
esac
"""


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


class MacCITests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="mac-ci-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        origin = self.tmp / "origin.git"
        git(self.tmp, "init", "--quiet", "--bare", "-b", "dev-swift", str(origin))
        seed = self.tmp / "seed"
        git(self.tmp, "clone", "--quiet", str(origin), str(seed))
        ident = ["-c", "user.name=t", "-c", "user.email=t@invalid"]
        (seed / "App/Config").mkdir(parents=True)
        (seed / ".gitignore").write_text("/build/\nApp/Config/Secrets.xcconfig\n")
        (seed / "README").write_text("base\n")
        (seed / "App/Config/Base.xcconfig").write_text("// base\n")
        git(seed, "add", ".")
        git(seed, *ident, "commit", "--quiet", "-m", "base")
        git(seed, "push", "--quiet", "origin", "HEAD:dev-swift")
        git(seed, "switch", "--quiet", "-c", "feature")
        (seed / "feature.txt").write_text("pr\n")
        git(seed, "add", ".")
        git(seed, *ident, "commit", "--quiet", "-m", "pr")
        self.head = git(seed, "rev-parse", "HEAD")
        git(seed, "push", "--quiet", "origin", f"HEAD:refs/pull/{PR}/head")
        self.repo = self.tmp / "repo"
        git(self.tmp, "clone", "--quiet", "-b", "dev-swift", str(origin), str(self.repo))
        (self.repo / "scripts").mkdir()
        shutil.copy(SCRIPT, self.repo / "scripts/mac-ci.sh")
        (self.repo / "App/Config/Secrets.xcconfig").write_text(f"GIPHY_API_KEY = {SECRET}\n")

        self.stubs = self.tmp / "stubs"
        self.stubs.mkdir()
        for name, body in (("gh", GH), ("xcodebuild", XCODEBUILD), ("xcrun", XCRUN)):
            path = self.stubs / name
            path.write_text(body)
            path.chmod(0o755)
        self.log = self.tmp / "stub.log"
        self.set_pr()
        self.set_results(passed=2997, failed=0)

    def set_pr(self, **overrides):
        pr = {"isCrossRepository": False, "state": "OPEN", "baseRefName": "dev-swift", "headRefOid": self.head}
        pr.update(overrides)
        (self.stubs / "pr.json").write_text(json.dumps(pr))

    def set_results(self, passed, failed, failed_names=()):
        (self.stubs / "summary.json").write_text(json.dumps({"passedTests": passed, "failedTests": failed}))
        cases = [{"nodeType": "Test Case", "result": "Failed", "nodeIdentifier": n, "name": n} for n in failed_names]
        cases.append({"nodeType": "Test Case", "result": "Passed", "nodeIdentifier": "Ok/passes()", "name": "passes()"})
        tree = {"testNodes": [{"nodeType": "Test Plan", "children": [{"nodeType": "Test Suite", "children": cases}]}]}
        (self.stubs / "tests.json").write_text(json.dumps(tree))

    def run_script(self, *args, **env):
        environ = {k: v for k, v in os.environ.items() if k != "CLAUDECODE"}
        environ.update({"PATH": f"{self.stubs}:{environ['PATH']}", "STUB_LOG": str(self.log),
                        "STUB_DIR": str(self.stubs), "NO_COLOR": "1", "MAC_CI_DIR": str(self.tmp / "work")})
        environ.update(env)
        return subprocess.run(["bash", "scripts/mac-ci.sh", *args], cwd=self.repo, env=environ,
                              capture_output=True, text=True, timeout=120)

    def stub_log(self):
        return self.log.read_text() if self.log.exists() else ""

    def comment(self):
        path = self.stubs / "comment.txt"
        return path.read_text() if path.exists() else None

    # ------------------------------------------------------------ refusals
    def test_a_fork_pr_is_refused_before_anything_is_fetched_or_built(self):
        self.set_pr(isCrossRepository=True)
        result = self.run_script(PR, "--ignore-load", "--post")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("fork", result.stderr)
        self.assertNotIn("xcodebuild", self.stub_log())
        self.assertFalse((self.tmp / "work").exists())
        self.assertIsNone(self.comment())

    def test_a_closed_pr_or_another_base_is_refused(self):
        for overrides in ({"state": "MERGED"}, {"baseRefName": "master"}):
            with self.subTest(**overrides):
                self.set_pr(**overrides)
                result = self.run_script(PR, "--ignore-load")
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertNotIn("xcodebuild build", self.stub_log())

    def test_a_head_that_moved_during_the_run_is_refused_and_nothing_is_posted(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_HEAD_LATER="f" * 40)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("moved", result.stderr)
        self.assertIsNone(self.comment())
        self.assertNotIn("Local App run:", result.stdout)

    def test_a_missing_keys_file_is_refused(self):
        (self.repo / "App/Config/Secrets.xcconfig").unlink()
        result = self.run_script(PR, "--ignore-load")
        self.assertEqual(result.returncode, 2)
        self.assertIn("Secrets.xcconfig", result.stderr)

    def test_bad_arguments_are_refused(self):
        for args in ((), ("12a",), ("7", "8"), ("7", "--nope")):
            with self.subTest(args=args):
                self.assertEqual(self.run_script(*args, "--ignore-load").returncode, 2)

    # ------------------------------------------------------------ the run
    def test_a_green_run_prints_and_posts_the_fixed_line(self):
        result = self.run_script(PR, "--ignore-load", "--post")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        line = next(l for l in result.stdout.splitlines() if "Local App run:" in l)
        self.assertRegex(line, r"Local App run: #7 head %s — 2997 passed / 0 failed, Release build OK, "
                               r"Xcode 27\.2 \(27B52\), simulator iOS 27\.2, \d{4}-\d\d-\d\d$" % self.head[:8])
        body = self.comment()
        self.assertTrue(body.startswith(line.split("] ", 1)[1]))
        self.assertIn("operator", body)
        self.assertNotIn("Claude Code", body)

    def test_an_agent_run_adds_the_claude_code_footer(self):
        self.run_script(PR, "--ignore-load", "--post", CLAUDECODE="1")
        self.assertTrue(self.comment().endswith("_Generated by [Claude Code](https://claude.ai/code)_"))

    def test_it_runs_the_ci_commands_on_a_fresh_simulator_of_the_newest_ios_27_and_deletes_it(self):
        self.run_script(PR, "--ignore-load")
        log = self.stub_log()
        self.assertIn("xcrun simctl create mac-ci-pr7 type.17pro com.apple.CoreSimulator.SimRuntime.iOS-27-2", log)
        self.assertIn("xcrun simctl delete NEW-SIM-UDID", log)
        self.assertNotIn("shutdown", log)
        test_cmd = next(l for l in log.splitlines() if l.startswith("xcodebuild build test"))
        for part in ("-scheme SwiftHFR", "-destination id=NEW-SIM-UDID", "-parallel-testing-enabled NO",
                     "-disableAutomaticPackageResolution", "-skipPackagePluginValidation", "CODE_SIGNING_ALLOWED=NO"):
            self.assertIn(part, test_cmd)
        release_cmd = next(l for l in log.splitlines() if "-configuration Release" in l)
        self.assertIn("-destination generic/platform=iOS", release_cmd)
        self.assertNotIn("ALLOW_MISSING_SECRETS", log)

    def test_it_builds_the_head_merged_with_dev_swift_and_cleans_up(self):
        self.run_script(PR, "--ignore-load")
        self.assertIn("keys-present", self.stub_log())
        self.assertEqual(git(self.repo, "rev-parse", "--abbrev-ref", "HEAD"), "dev-swift")
        self.assertEqual(len(git(self.repo, "worktree", "list").splitlines()), 1)
        self.assertFalse((self.tmp / "work" / f"pr7-{self.head[:8]}" / "worktree").exists())
        self.assertTrue((self.tmp / "work" / f"pr7-{self.head[:8]}" / "logs").is_dir())

    def test_failures_are_named_and_the_exit_status_is_1(self):
        self.set_results(passed=2990, failed=2, failed_names=("A/one()", "B/two()"))
        result = self.run_script(PR, "--ignore-load", "--post", STUB_TEST_RC="65")
        self.assertEqual(result.returncode, 1)
        self.assertIn("2990 passed / 2 failed", self.comment())
        self.assertIn("Failed: A/one(), B/two()", self.comment())

    def test_a_failed_release_build_is_reported(self):
        result = self.run_script(PR, "--ignore-load", STUB_RELEASE_RC="65")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Release build FAILED", result.stderr)

    def test_the_keys_are_never_printed(self):
        result = self.run_script(PR, "--ignore-load", "--post", "--keep", STUB_TEST_RC="65")
        self.assertNotIn(SECRET, result.stdout + result.stderr + self.stub_log() + (self.comment() or ""))
        for path in (self.tmp / "work").rglob("*.log"):
            self.assertNotIn(SECRET, path.read_text())


if __name__ == "__main__":
    unittest.main()

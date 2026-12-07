"""Rules of scripts/mac-ci.sh (#1623), run end to end against stub tools.

Each test builds a throwaway repository whose "origin" is a local bare repository holding dev-swift (one commit ahead
of the PR's base) and the PR's refs/pull/<n>/head, with a fake App/Config/Secrets.xcconfig in the main checkout. Stub
`gh`, `xcodebuild` and `xcrun` come first on PATH: they log their arguments, answer from files and never contact
GitHub or Apple. The stub xcodebuild prints its environment and every xcconfig of the tree it builds, as the real one
writes build settings into its log. Runs on Linux (the CI job "Fixture tooling tests") as on a Mac: the load check is
skipped with --ignore-load.
"""
import json
import os
import shutil
import signal
import subprocess
import tempfile
import time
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
    if [ "$n" -gt 2 ] && [ -n "${STUB_HEAD_MOVES_AFTER_COMMENT:-}" ]; then echo "$STUB_HEAD_MOVES_AFTER_COMMENT"; exit 0; fi
    if [ "$n" -gt 1 ] && [ -n "${STUB_HEAD_FAILS_LATER:-}" ]; then exit 1; fi
    if [ "$n" -gt 1 ] && [ -n "${STUB_HEAD_LATER:-}" ]; then echo "$STUB_HEAD_LATER"; exit 0; fi
  fi
  python3 -c 'import json, sys; v = json.load(open(sys.argv[1]))[sys.argv[2]]; print(str(v).lower() if isinstance(v, bool) else v)' "$STUB_DIR/pr.json" "$field"
  exit 0
fi
if [ "$1 $2" = "pr comment" ]; then
  [ -z "${STUB_COMMENT_FAILS:-}" ] || exit 1
  while [ $# -gt 0 ]; do [ "$1" = "--body" ] && printf '%s' "$2" >"$STUB_DIR/comment.txt"; shift; done
  echo "https://github.com/ezzz/HFRnow/pull/7#issuecomment-4242"
  exit 0
fi
if [ "$1" = "api" ]; then
  [ -z "${STUB_API_FAILS:-}" ] || exit 1
  printf '%s\n' "$*" >>"$STUB_DIR/statuses.txt"
  exit 0
fi
exit 1
"""

XCODEBUILD = r"""#!/bin/bash
printf 'xcodebuild %s (in %s)\n' "$*" "$(basename "$PWD")" >>"$STUB_LOG"
if [ "$1" = "-version" ]; then echo "Xcode 27.2${STUB_XCODE_PAD:-}"; echo "Build version 27B52"; exit 0; fi
[ "$1 $2" = "build test" ] && echo $$ >"$STUB_DIR/test-pid"
case "$*" in *HFRKit-Package*) exit "${STUB_ENGINE_BUILD_RC:-0}" ;; esac
[ -f App/Config/Secrets.xcconfig ] && echo "keys-present" >>"$STUB_LOG"
[ -f base-extra.txt ] && echo "base-merged" >>"$STUB_LOG"
[ -f feature.txt ] && echo "head-present" >>"$STUB_LOG"
# What the real xcodebuild leaks into its log: the environment and every build setting.
env | sort
cat App/Config/*.xcconfig 2>/dev/null
rb=""; dd=""; release=0
while [ $# -gt 0 ]; do
  case "$1" in
    -resultBundlePath) rb="$2"; shift 2 ;;
    -derivedDataPath) dd="$2"; shift 2 ;;
    Release) release=1; shift ;;
    *) shift ;;
  esac
done
[ -n "$dd" ] && mkdir -p "$dd"
if [ "$release" = 1 ]; then exit "${STUB_RELEASE_RC:-0}"; fi
if [ -n "${STUB_TEST_SLEEP:-}" ]; then
  trap '' TERM
  sleep "$STUB_TEST_SLEEP"
fi
[ -n "$rb" ] && [ -z "${STUB_NO_BUNDLE:-}" ] && mkdir -p "$rb"
exit "${STUB_TEST_RC:-0}"
"""

SWIFT = r"""#!/bin/bash
printf 'swift %s (in %s)\n' "$*" "$(basename "$PWD")" >>"$STUB_LOG"
[ -z "${STUB_SWIFT_SLEEP:-}" ] || { trap '' TERM; sleep "$STUB_SWIFT_SLEEP"; }
exit "${STUB_SWIFT_RC:-0}"
"""

XCRUN = r"""#!/bin/bash
printf 'xcrun %s\n' "$*" >>"$STUB_LOG"
case "$1 $2" in
  "simctl list")
    case "$3" in
      devicetypes) cat "$STUB_DIR/devicetypes.json" ;;
      runtimes) cat "$STUB_DIR/runtimes.json" ;;
      *) exit 1 ;;
    esac ;;
  "simctl create") echo "NEW-SIM-UDID" ;;
  "simctl delete"|"simctl shutdown") ;;
  "xcresulttool get")
    if [ "$4" = summary ]; then cat "$STUB_DIR/summary.json"; else cat "$STUB_DIR/tests.json"; fi ;;
  *) exit 1 ;;
esac
"""

TYPE_PREFIX = "com.apple.CoreSimulator.SimDeviceType."
RUNTIME_PREFIX = "com.apple.CoreSimulator.SimRuntime."
# Deliberately listed with the 17e first: the pick must not depend on the order.
DEVICE_TYPES = [
    {"identifier": TYPE_PREFIX + "iPhone-17e", "name": "iPhone 17e"},
    {"identifier": TYPE_PREFIX + "iPhone-18-Pro-Max", "name": "iPhone 18 Pro Max"},
    {"identifier": TYPE_PREFIX + "iPhone-18-Pro", "name": "iPhone 18 Pro"},
    {"identifier": TYPE_PREFIX + "iPad-Pro", "name": "iPad Pro"},
]
RUNTIMES = [
    {"identifier": RUNTIME_PREFIX + "iOS-26-4", "isAvailable": True},
    {"identifier": RUNTIME_PREFIX + "iOS-27-2-iPhone19-4", "isAvailable": True},
    {"identifier": RUNTIME_PREFIX + "iOS-27-2", "isAvailable": True},
    {"identifier": RUNTIME_PREFIX + "iOS-27-0", "isAvailable": True},
]


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    # A zombie is dead for our purpose; on Linux, read its state.
    stat = Path(f"/proc/{pid}/stat")
    return not (stat.exists() and stat.read_text().split(")")[-1].split()[0] == "Z")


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
        (seed / "Packages/HFRKit").mkdir(parents=True)
        (seed / "Packages/HFRKit/Package.swift").write_text("// stub\n")
        (seed / ".gitignore").write_text("/build/\nApp/Config/Secrets.xcconfig\n")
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
        # dev-swift moves on after the PR branched: CI's merge ref holds both.
        git(seed, "switch", "--quiet", "dev-swift")
        (seed / "base-extra.txt").write_text("later\n")
        git(seed, "add", ".")
        git(seed, *ident, "commit", "--quiet", "-m", "later on dev-swift")
        git(seed, "push", "--quiet", "origin", "HEAD:dev-swift")
        self.repo = self.tmp / "repo"
        git(self.tmp, "clone", "--quiet", "-b", "dev-swift", str(origin), str(self.repo))
        (self.repo / "scripts").mkdir()
        shutil.copy(SCRIPT, self.repo / "scripts/mac-ci.sh")
        (self.repo / "App/Config/Secrets.xcconfig").write_text(f"GIPHY_API_KEY = {SECRET}\n")

        self.stubs = self.tmp / "stubs"
        self.stubs.mkdir()
        for name, body in (("gh", GH), ("xcodebuild", XCODEBUILD), ("xcrun", XCRUN), ("swift", SWIFT)):
            path = self.stubs / name
            path.write_text(body)
            path.chmod(0o755)
        self.log = self.tmp / "stub.log"
        self.work = self.tmp / "work" / f"pr7-{self.head[:8]}"
        self.set_pr()
        self.set_devices()
        self.set_results(passed=2997, failed=0)

    def set_pr(self, **overrides):
        pr = {"isCrossRepository": False, "state": "OPEN", "baseRefName": "dev-swift", "headRefOid": self.head}
        pr.update(overrides)
        (self.stubs / "pr.json").write_text(json.dumps(pr))

    def set_devices(self, types=None, runtimes=None):
        (self.stubs / "devicetypes.json").write_text(json.dumps({"devicetypes": types or DEVICE_TYPES}))
        (self.stubs / "runtimes.json").write_text(json.dumps({"runtimes": runtimes or RUNTIMES}))

    def set_results(self, passed, failed, failed_names=()):
        (self.stubs / "summary.json").write_text(json.dumps({"passedTests": passed, "failedTests": failed}))
        cases = [{"nodeType": "Test Case", "result": "Failed", "nodeIdentifier": n, "name": n} for n in failed_names]
        cases.append({"nodeType": "Test Case", "result": "Passed", "nodeIdentifier": "Ok/passes()", "name": "passes()"})
        tree = {"testNodes": [{"nodeType": "Test Plan", "children": [{"nodeType": "Test Suite", "children": cases}]}]}
        (self.stubs / "tests.json").write_text(json.dumps(tree))

    def environ(self, **env):
        environ = {k: v for k, v in os.environ.items() if k not in ("CLAUDECODE", "ALLOW_MISSING_SECRETS")}
        environ.update({"PATH": f"{self.stubs}:{environ['PATH']}", "STUB_LOG": str(self.log),
                        "STUB_DIR": str(self.stubs), "NO_COLOR": "1", "MAC_CI_DIR": str(self.tmp / "work"),
                        "MAC_CI_RETRY_SEC": "0"})
        environ.update(env)
        return environ

    def run_script(self, *args, **env):
        return subprocess.run(["bash", "scripts/mac-ci.sh", *args], cwd=self.repo, env=self.environ(**env),
                              capture_output=True, text=True, timeout=120)

    def stub_log(self):
        return self.log.read_text() if self.log.exists() else ""

    def comment(self):
        path = self.stubs / "comment.txt"
        return path.read_text() if path.exists() else None

    def statuses(self):
        path = self.stubs / "statuses.txt"
        return path.read_text().splitlines() if path.exists() else []

    def assert_nothing_built(self):
        self.assertNotIn("xcodebuild build", self.stub_log())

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
                self.assert_nothing_built()

    def test_a_head_that_differs_from_the_fetched_one_is_refused_before_building(self):
        self.set_pr(headRefOid="a" * 40)
        result = self.run_script(PR, "--ignore-load", "--post")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("moved while fetching", result.stderr)
        self.assert_nothing_built()
        self.assertIsNone(self.comment())

    def test_a_head_that_moved_during_the_run_is_refused_and_nothing_is_posted(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_HEAD_LATER="f" * 40)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("moved during the run", result.stderr)
        self.assertIsNone(self.comment())
        self.assertNotIn("Local App run:", result.stdout + result.stderr)

    def test_an_unreadable_head_after_the_run_is_not_called_a_move(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_HEAD_FAILS_LATER="1")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("Could not read", result.stderr)
        self.assertNotIn("moved", result.stderr)
        self.assertEqual(self.stub_log().count("--json headRefOid"), 4)
        self.assertIsNone(self.comment())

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
                               r"Xcode 27\.2 \(27B52\), simulator iPhone 18 Pro iOS 27\.2, \d{4}-\d\d-\d\d$" % self.head[:8])
        body = self.comment()
        self.assertTrue(body.startswith(line.split("] ", 1)[1]))
        self.assertIn("operator", body)
        self.assertNotIn("Claude Code", body)

    def test_an_agent_run_adds_the_claude_code_footer(self):
        self.run_script(PR, "--ignore-load", "--post", CLAUDECODE="1")
        self.assertTrue(self.comment().endswith("_Generated by [Claude Code](https://claude.ai/code)_"))

    def test_it_runs_the_ci_commands_with_the_ci_flags(self):
        self.run_script(PR, "--ignore-load")
        log = self.stub_log().splitlines()
        test_cmd = next(l for l in log if l.startswith("xcodebuild build test"))
        release_cmd = next(l for l in log if "-configuration Release" in l)
        for cmd in (test_cmd, release_cmd):
            for part in ("-project App/SwiftHFR.xcodeproj", "-scheme SwiftHFR", "-disableAutomaticPackageResolution",
                         "-skipPackagePluginValidation", "CODE_SIGNING_ALLOWED=NO", "ALLOW_MISSING_SECRETS=YES"):
                self.assertIn(part, cmd)
        self.assertIn("-destination id=NEW-SIM-UDID", test_cmd)
        self.assertIn("-parallel-testing-enabled NO", test_cmd)
        self.assertIn("-destination generic/platform=iOS", release_cmd)

    def created(self):
        return next((l for l in self.stub_log().splitlines() if l.startswith("xcrun simctl create")), "")

    def test_it_creates_a_fresh_fixed_device_on_the_newest_plain_ios_27_runtime_and_deletes_it(self):
        result = self.run_script(PR, "--ignore-load")
        self.assertEqual(self.created(), f"xcrun simctl create mac-ci-pr7 {TYPE_PREFIX}iPhone-18-Pro {RUNTIME_PREFIX}iOS-27-2")
        self.assertIn("simulator iPhone 18 Pro iOS 27.2,", result.stdout)
        self.assertIn("xcrun simctl delete NEW-SIM-UDID", self.stub_log())
        self.assertNotIn("shutdown", self.stub_log())

    def test_the_device_type_does_not_depend_on_the_order_of_the_installed_types(self):
        self.set_devices(types=list(reversed(DEVICE_TYPES)))
        self.run_script(PR, "--ignore-load")
        self.assertIn(f"{TYPE_PREFIX}iPhone-18-Pro {RUNTIME_PREFIX}iOS-27-2", self.created())

    def test_a_device_specific_runtime_is_never_picked(self):
        self.set_devices(runtimes=[r for r in RUNTIMES if r["identifier"].endswith(("iOS-27-2-iPhone19-4", "iOS-27-0"))])
        self.run_script(PR, "--ignore-load")
        self.assertTrue(self.created().endswith(RUNTIME_PREFIX + "iOS-27-0"), self.created())

    def test_the_device_type_can_be_overridden(self):
        result = self.run_script(PR, "--ignore-load", MAC_CI_DEVICE_TYPE=TYPE_PREFIX + "iPhone-18-Pro-Max")
        self.assertIn(f"{TYPE_PREFIX}iPhone-18-Pro-Max {RUNTIME_PREFIX}iOS-27-2", self.created())
        self.assertIn("simulator iPhone 18 Pro Max iOS 27.2,", result.stdout)

    def test_a_missing_device_type_or_runtime_is_refused_before_anything_is_built(self):
        cases = (
            dict(types=[t for t in DEVICE_TYPES if not t["identifier"].endswith("iPhone-18-Pro")]),
            dict(runtimes=[RUNTIMES[0], RUNTIMES[1]]),
        )
        for kwargs in cases:
            with self.subTest(kwargs=list(kwargs)):
                self.set_devices(**kwargs)
                result = self.run_script(PR, "--ignore-load")
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertEqual(self.created(), "")
                self.assert_nothing_built()

    def test_the_device_name_is_in_the_status_description(self):
        self.run_script(PR, "--ignore-load", "--post")
        desc = next(s for s in self.statuses() if "app-tests/mac" in s)
        self.assertIn("simulator iPhone 18 Pro iOS 27.2", desc)

    def test_it_builds_the_head_merged_with_the_current_dev_swift_and_cleans_up(self):
        self.run_script(PR, "--ignore-load")
        log = self.stub_log()
        self.assertIn("head-present", log)
        self.assertIn("base-merged", log)
        self.assertEqual(git(self.repo, "rev-parse", "--abbrev-ref", "HEAD"), "dev-swift")
        self.assertEqual(len(git(self.repo, "worktree", "list").splitlines()), 1)
        self.assertEqual(git(self.repo, "for-each-ref", "refs/mac-ci"), "")
        self.assertFalse((self.work / "worktree").exists())
        self.assertFalse((self.work / "DerivedData").exists())
        self.assertTrue((self.work / "logs").is_dir())

    def test_keep_keeps_the_worktree_and_derived_data(self):
        self.run_script(PR, "--ignore-load", "--keep")
        self.assertTrue((self.work / "worktree").is_dir())
        self.assertTrue((self.work / "DerivedData").is_dir())

    def test_failures_are_named_sanitised_and_the_exit_status_is_1(self):
        self.set_results(passed=2990, failed=2, failed_names=("A/one()", "B/two()\n@someone <b>x</b>"))
        result = self.run_script(PR, "--ignore-load", "--post", STUB_TEST_RC="65")
        self.assertEqual(result.returncode, 1)
        body = self.comment()
        self.assertIn("2990 passed / 2 failed", body)
        self.assertIn("Failed: A/one(), B/two()__someone__b_x_/b_", body)
        self.assertNotIn("@", body)

    def test_a_failed_test_step_without_failed_tests_is_not_green(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_TEST_RC="65")
        self.assertEqual(result.returncode, 1)
        self.assertIn("0 failed", self.comment())
        self.assertIn("build or launch error", self.comment())

    def test_an_unreadable_result_bundle_says_so(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_TEST_RC="65", STUB_NO_BUNDLE="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("? passed / ? failed", self.comment())
        self.assertIn("Result bundle unreadable (test step exit 65)", self.comment())

    def test_a_failed_release_build_is_reported(self):
        result = self.run_script(PR, "--ignore-load", STUB_RELEASE_RC="65")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Release build FAILED", result.stderr)

    def test_a_test_step_past_the_limit_is_stopped_even_if_it_ignores_term(self):
        start = time.monotonic()
        result = self.run_script(PR, "--ignore-load", MAC_CI_TEST_TIMEOUT_MIN="0", MAC_CI_KILL_GRACE_SEC="1",
                                 STUB_TEST_SLEEP="60")
        self.assertLess(time.monotonic() - start, 30)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Test step stopped at 0 min", result.stderr)
        self.assertIn("xcrun simctl shutdown NEW-SIM-UDID", self.stub_log())
        self.assertFalse(alive(int((self.stubs / "test-pid").read_text())))

    def test_an_interrupted_run_stops_the_build_and_cleans_up(self):
        proc = subprocess.Popen(["bash", "scripts/mac-ci.sh", PR, "--ignore-load"], cwd=self.repo,
                                env=self.environ(STUB_TEST_SLEEP="60", MAC_CI_KILL_GRACE_SEC="1"),
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        pid_file = self.stubs / "test-pid"
        deadline = time.monotonic() + 30
        while not pid_file.exists() and time.monotonic() < deadline:
            time.sleep(0.2)
        self.assertTrue(pid_file.exists())
        proc.send_signal(signal.SIGTERM)
        proc.communicate(timeout=30)
        self.assertEqual(proc.returncode, 130)
        self.assertFalse(alive(int(pid_file.read_text())))
        self.assertFalse((self.work / "worktree").exists())
        self.assertIn("xcrun simctl delete NEW-SIM-UDID", self.stub_log())

    # ------------------------------------------------------------ statuses and the engine job
    def test_a_green_run_posts_both_statuses_on_the_validated_sha_targeting_the_comment(self):
        result = self.run_script(PR, "--ignore-load", "--post")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        app, engine = self.statuses()
        for row, context in ((app, "app-tests/mac"), (engine, "engine-tests/mac")):
            self.assertIn(f"api -X POST repos/ezzz/HFRnow/statuses/{self.head} ", row)
            self.assertIn("-f state=success", row)
            self.assertIn(f"-f context={context}", row)
            self.assertIn("-f target_url=https://github.com/ezzz/HFRnow/pull/7#issuecomment-4242", row)
        self.assertIn("-f description=2997 passed / 0 failed, Release build OK, Xcode 27.2 (27B52), simulator iPhone 18 Pro iOS 27.2", app)
        self.assertIn("-f description=swift test OK, iOS 27 simulator build OK, Xcode 27.2 (27B52)", engine)
        self.assertIn("Local engine run:", self.comment())

    def test_it_runs_the_ci_engine_commands(self):
        self.run_script(PR, "--ignore-load", "--post")
        log = self.stub_log().splitlines()
        self.assertIn("swift test --package-path Packages/HFRKit --parallel (in worktree)", log)
        build = next(l for l in log if "-scheme HFRKit-Package" in l)
        self.assertTrue(build.endswith("(in HFRKit)"), build)
        for part in ("xcodebuild build", "-destination generic/platform=iOS Simulator", "-skipPackagePluginValidation",
                     "CODE_SIGNING_ALLOWED=NO"):
            self.assertIn(part, build)

    def test_without_post_nothing_engine_nor_status_runs(self):
        self.run_script(PR, "--ignore-load")
        self.assertNotIn("swift test", self.stub_log())
        self.assertNotIn("HFRKit-Package", self.stub_log())
        self.assertEqual(self.statuses(), [])

    def test_a_failed_app_run_posts_failure_for_the_app_and_success_for_the_engine(self):
        self.set_results(passed=2990, failed=2, failed_names=("A/one()",))
        result = self.run_script(PR, "--ignore-load", "--post", STUB_TEST_RC="65")
        self.assertEqual(result.returncode, 1)
        app, engine = self.statuses()
        self.assertIn("-f state=failure", app)
        self.assertIn("-f description=2990 passed / 2 failed, Release build OK", app)
        self.assertIn("-f state=success", engine)

    def test_a_failed_engine_job_posts_failure_for_the_engine_only(self):
        for env in ({"STUB_SWIFT_RC": "1"}, {"STUB_ENGINE_BUILD_RC": "65"}):
            with self.subTest(**env):
                (self.stubs / "statuses.txt").unlink(missing_ok=True)
                result = self.run_script(PR, "--ignore-load", "--post", **env)
                self.assertEqual(result.returncode, 1)
                app, engine = self.statuses()
                self.assertIn("-f state=success", app)
                self.assertIn("-f state=failure", engine)
                self.assertIn("FAILED", engine)

    def test_a_head_that_moves_after_the_comment_posts_no_status(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_HEAD_MOVES_AFTER_COMMENT="e" * 40)
        self.assertEqual(result.returncode, 3, result.stdout + result.stderr)
        self.assertIn("no status posted", result.stdout)
        self.assertEqual(self.statuses(), [])

    def test_a_failed_comment_is_a_warning_and_the_statuses_link_to_the_pr(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_COMMENT_FAILS="1")
        self.assertEqual(result.returncode, 3, result.stdout + result.stderr)
        self.assertIn("Could not post the result comment", result.stdout)
        self.assertNotIn("Posted on #7", result.stdout)
        for row in self.statuses():
            self.assertIn("-f target_url=https://github.com/ezzz/HFRnow/pull/7 ", row + " ")

    def test_a_failed_job_wins_over_a_failed_status_post(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_SWIFT_RC="1", STUB_API_FAILS="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Posting a commit status failed", result.stdout)

    def test_an_engine_step_past_its_limit_is_named(self):
        result = self.run_script(PR, "--ignore-load", "--post", MAC_CI_ENGINE_TIMEOUT_MIN="0",
                                 MAC_CI_KILL_GRACE_SEC="1", STUB_SWIFT_SLEEP="60")
        self.assertEqual(result.returncode, 1)
        self.assertIn("swift test STOPPED AT 0 MIN", result.stderr)
        self.assertIn("-f description=swift test STOPPED AT 0 MIN", self.statuses()[1])

    def test_a_failing_status_post_is_reported_not_silent(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_API_FAILS="1")
        self.assertEqual(result.returncode, 3)
        self.assertIn("Posting a commit status failed", result.stdout)

    def test_a_long_description_is_cut_at_140_characters(self):
        result = self.run_script(PR, "--ignore-load", "--post", STUB_XCODE_PAD="-pad" + "x" * 200)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for row in self.statuses():
            description = row.split("-f description=")[1].split(" -f target_url")[0]
            self.assertEqual(len(description), 140)

    # ------------------------------------------------------------ keys
    def test_the_keys_file_is_never_copied_nor_printed(self):
        result = self.run_script(PR, "--ignore-load", "--post", "--keep", STUB_TEST_RC="65",
                                 ALLOW_MISSING_SECRETS="NO")
        self.assertNotIn("keys-present", self.stub_log())
        self.assertFalse((self.work / "worktree/App/Config/Secrets.xcconfig").exists())
        texts = [result.stdout, result.stderr, self.stub_log(), self.comment() or ""]
        texts += [p.read_text() for p in self.work.rglob("*.log")]
        self.assertIn("PATH=", (self.work / "logs/test.log").read_text())  # the stub's settings dump reached the log
        for text in texts:
            self.assertNotIn(SECRET, text)


if __name__ == "__main__":
    unittest.main()

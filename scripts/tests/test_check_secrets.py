"""Tests for the missing-keys build check (#1581, ADR 0007): scripts/check-secrets.sh, its build phase, its CI opt-out."""
import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
SCRIPT = ROOT / "scripts/check-secrets.sh"
PROJECT = ROOT / "App/SwiftHFR.xcodeproj/project.pbxproj"
WORKFLOWS = ROOT / ".github/workflows"
SENTINEL = "zq9-sentinel-value"  # stands for a key value; must never reach the output
FULL = {"REHOST_BASE_URL": "https://h.invalid", "REHOST_API_KEY": SENTINEL, "GIPHY_API_KEY": SENTINEL}


def run(configuration, settings, **extra):
    env = {"PATH": "/usr/bin:/bin", "CONFIGURATION": configuration, **settings, **extra}
    done = subprocess.run(["/bin/sh", str(SCRIPT)], env=env, capture_output=True, text=True)
    return done.returncode, done.stdout + done.stderr


class CheckSecretsTests(unittest.TestCase):
    def test_keys_present_passes_silently_everywhere(self):
        for config in ("Debug", "Beta", "Release"):
            self.assertEqual(run(config, FULL), (0, ""), config)

    def test_beta_and_release_fail_naming_the_missing_settings(self):
        for config in ("Beta", "Release"):
            code, out = run(config, {**FULL, "GIPHY_API_KEY": "", "REHOST_API_KEY": ""})
            self.assertEqual(code, 1, config)
            self.assertIn("error:", out)
            self.assertIn("REHOST_API_KEY GIPHY_API_KEY", out)
            self.assertNotIn("REHOST_BASE_URL", out)
            self.assertIn("Secrets.xcconfig.example", out)
            self.assertIn("ADR 0007", out)

    def test_unset_counts_as_empty(self):
        code, out = run("Release", {})
        self.assertEqual(code, 1)
        self.assertIn("REHOST_BASE_URL REHOST_API_KEY GIPHY_API_KEY", out)

    def test_debug_warns_and_passes(self):
        code, out = run("Debug", {})
        self.assertEqual(code, 0)
        self.assertTrue(out.startswith("warning:"), out)

    def test_opt_out_needs_exactly_yes(self):
        self.assertEqual(run("Release", {}, ALLOW_MISSING_SECRETS="YES"), (0, ""))
        for value in ("", "NO", "yes", "1"):
            self.assertEqual(run("Release", {}, ALLOW_MISSING_SECRETS=value)[0], 1, value)

    def test_no_value_is_ever_printed(self):
        _, out = run("Release", {"REHOST_API_KEY": SENTINEL})
        self.assertNotIn(SENTINEL, out)


class WiringTests(unittest.TestCase):
    def test_opt_out_only_on_the_ci_xcodebuild_lines(self):
        # Every place that spells the opt-out: the CI xcodebuild commands (ci.yml, compile-check.yml, ios26-smoke.yml) and nothing else.
        hits = []
        for path in [*ROOT.glob("scripts/**/*"), *ROOT.glob("App/**/*"), *WORKFLOWS.glob("*.yml"),
                     *ROOT.glob("*.md"), *ROOT.glob("docs/**/*.md")]:
            if path.is_file() and path != SCRIPT and path.suffix != ".py":
                try:
                    text = path.read_text(encoding="utf-8")
                except UnicodeDecodeError:
                    continue
                if "ALLOW_MISSING_SECRETS" in text:
                    hits.append(path.relative_to(ROOT).as_posix())
        self.assertEqual(sorted(hits), [".github/workflows/ci.yml", ".github/workflows/compile-check.yml",
                                        ".github/workflows/ios26-smoke.yml", "scripts/mac-ci.sh", "scripts/release-testflight.sh"])
        ci = (WORKFLOWS / "ci.yml").read_text(encoding="utf-8")
        compile_check = (WORKFLOWS / "compile-check.yml").read_text(encoding="utf-8")
        smoke = (WORKFLOWS / "ios26-smoke.yml").read_text(encoding="utf-8")
        for text, expected in ((ci, 2), (compile_check, 1), (smoke, 1)):
            commands = re.findall(r"xcodebuild (?:build|build-for-testing)[^\n]*(?:\n\s+-[^\n]*)*", text)
            self.assertEqual(len([c for c in commands if "ALLOW_MISSING_SECRETS=YES" in c]), expected)
            self.assertEqual(text.count("ALLOW_MISSING_SECRETS"), expected)

    def test_release_script_never_passes_the_opt_out(self):
        text = (ROOT / "scripts/release-testflight.sh").read_text(encoding="utf-8")
        # The only mention is the unset that keeps an exported opt-out out of the archive.
        self.assertEqual(re.findall(r"^.*ALLOW_MISSING_SECRETS.*$", text, re.M), ["unset ALLOW_MISSING_SECRETS"])

    def test_mac_ci_passes_the_opt_out_exactly_as_ci_does(self):
        text = (ROOT / "scripts/mac-ci.sh").read_text(encoding="utf-8")
        # One mention: the flags shared by its two xcodebuild commands, as the CI App job passes them (#1624).
        lines = re.findall(r"^.*ALLOW_MISSING_SECRETS.*$", text, re.M)
        self.assertEqual(len(lines), 1)
        self.assertIn("CODE_SIGNING_ALLOWED=NO ALLOW_MISSING_SECRETS=YES)", lines[0])
        self.assertEqual(len(re.findall(r'exec xcodebuild build [^\n]*"\$\{COMMON\[@\]\}"', text)), 2)

    def test_pbxproj_object_ids_are_unique(self):
        project = PROJECT.read_text(encoding="utf-8")
        ids = re.findall(r"^\t\t([0-9A-F]{24}) /\* .*? \*/ = \{", project, re.M)
        self.assertEqual(sorted(i for i in set(ids) if ids.count(i) > 1), [])

    def test_app_target_runs_the_check_before_compiling(self):
        project = PROJECT.read_text(encoding="utf-8")
        target = re.search(r"/\* SwiftHFR \*/ = \{\n\t\t\tisa = PBXNativeTarget;.*?buildPhases = \((.*?)\);", project, re.S)
        phases = re.findall(r"\(\) /\* (.*?) \*/|[0-9A-F]{24} /\* (.*?) \*/", target.group(1))
        names = [a or b for a, b in phases]
        self.assertEqual(names[0], "Check secrets")
        first = re.match(r"\s*([0-9A-F]{24})", target.group(1)).group(1)
        self.assertRegex(project, first + r" /\* Check secrets \*/ = \{\n\t\t\tisa = PBXShellScriptBuildPhase;")
        shell = re.search(r"/\* Check secrets \*/ = \{\n\t\t\tisa = PBXShellScriptBuildPhase;(.*?)\n\t\t\};", project, re.S).group(1)
        self.assertIn("scripts/check-secrets.sh", shell)
        self.assertIn("alwaysOutOfDate = 1;", shell)


if __name__ == "__main__":
    unittest.main()

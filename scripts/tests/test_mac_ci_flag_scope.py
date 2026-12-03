"""Tests of scripts/mac_ci_flag_scope.py (#1639): a PR that touches the Mac CI flag touches nothing else."""
import io
import sys
import unittest
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import mac_ci_flag_scope as scope  # noqa: E402

FLAG = ".github/mac-ci-workaround"


class CheckTests(unittest.TestCase):
    def test_flag_alone_passes(self):
        self.assertTrue(scope.check([FLAG])[0])

    def test_no_flag_passes_whatever_else_changes(self):
        self.assertTrue(scope.check(["App/X.swift", "docs/a.md"])[0])
        self.assertTrue(scope.check([])[0])

    def test_flag_with_another_file_fails(self):
        ok, message = scope.check([FLAG, "scripts/mac_validation_gate.py"])
        self.assertFalse(ok)
        self.assertIn("scripts/mac_validation_gate.py", message)

    def test_flag_with_the_flag_parser_fails(self):
        self.assertFalse(scope.check([FLAG, "scripts/mac_ci_flag.py"])[0])

    def test_blank_lines_and_duplicates_are_ignored(self):
        self.assertTrue(scope.check(["", FLAG, FLAG, "  "])[0])

    def test_lookalike_paths_are_other_files(self):
        self.assertFalse(scope.check([FLAG, FLAG + ".bak"])[0])
        self.assertTrue(scope.check([FLAG + ".bak"])[0])


class MainTests(unittest.TestCase):
    def run_main(self, text):
        out = io.StringIO()
        with redirect_stdout(out):
            code = scope.main(stdin=io.StringIO(text))
        return code, out.getvalue()

    def test_exit_codes(self):
        self.assertEqual(self.run_main(FLAG + "\n")[0], 0)
        code, out = self.run_main(FLAG + "\nREADME.md\n")
        self.assertEqual(code, 1)
        self.assertIn("::error", out)


class WorkflowWiringTests(unittest.TestCase):
    """ci.yml's job `mac-ci-flag` (text checks: no YAML parser in the stdlib)."""

    @classmethod
    def setUpClass(cls):
        text = (Path(__file__).resolve().parents[2] / ".github/workflows/ci.yml").read_text()
        start = text.index("\n  mac-ci-flag:")
        cls.job = text[start:text.index("\n  engine-apple:", start)]
        cls.workflow = text

    def test_scope_step_precedes_the_flag_step_and_is_fail_closed(self):
        scope, flag = self.job.index("id: scope"), self.job.index("id: flag")
        self.assertLess(scope, flag)
        step = self.job[scope:flag]
        self.assertIn("github.event_name == 'pull_request'", step)
        self.assertIn("shell: bash", step)
        self.assertIn("set -euo pipefail", step)
        self.assertNotIn("| python3", step)

    def macos_job(self, key, next_key):
        start = self.workflow.index(f"\n  {key}:")
        return self.workflow[start:self.workflow.index(f"\n  {next_key}:", start)]

    def test_both_macos_jobs_run_and_fail_on_a_failed_scope(self):
        failed = "needs.mac-ci-flag.outputs.scope == 'failure'"
        for key, nxt in (("engine-apple", "app-changes"), ("app", "")):
            job = self.macos_job(key, nxt) if nxt else self.workflow[self.workflow.index(f"\n  {key}:"):]
            head = job[:job.index("steps:")]
            self.assertIn(failed, head[head.index("if:"):head.index("runs-on")], key + " if")  # runs when change detection skips
            self.assertIn(failed, head[head.index("runs-on"):], key + " runs-on")
            self.assertIn(failed, job[job.index("steps:"):], key + " failing step")

    def test_scripts_run_from_the_base_branch_on_a_pull_request(self):
        self.assertIn('git show "origin/$BASE_REF:$script"', self.job)  # flag parser
        self.assertEqual(self.workflow.count('contents/$script?ref=$BASE_REF'), 2)  # the gate, in each macOS job

    def test_scope_outcome_is_a_job_output(self):
        self.assertIn("scope: ${{ steps.scope.outcome }}", self.job)


if __name__ == "__main__":
    unittest.main()

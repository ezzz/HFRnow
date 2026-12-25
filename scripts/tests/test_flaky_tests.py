"""Tests for the app-test quarantine list (#1571): scripts/flaky_tests.py and .github/flaky-tests.txt."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import flaky_tests  # noqa: E402

CI = (ROOT / ".github/workflows/ci.yml").read_text()


def listing(text):
    handle = tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False)
    handle.write(text)
    handle.close()
    return Path(handle.name)


class QuarantineListTests(unittest.TestCase):
    def test_the_committed_list_is_valid_and_every_test_exists(self):
        self.assertEqual(flaky_tests.problems(), [])
        self.assertGreater(len(flaky_tests.entries()), 0)

    def test_an_entry_without_an_issue_is_refused(self):
        with self.assertRaises(ValueError):
            flaky_tests.entries(listing("SwiftHFRTests/A/b()\n"))

    def test_an_unknown_test_is_reported(self):
        found = flaky_tests.problems(listing("SwiftHFRTests/NoSuchSuite/noSuchTest()  #1\n"))
        self.assertEqual(len(found), 1)

    def test_wrong_labels_or_a_function_of_another_suite_are_reported(self):
        wrong_labels = flaky_tests.problems(listing("SwiftHFRTests/ReaderCoverRailHostedTests/theBarsAndThePageStayStillAtTheEnd()  #1\n"))
        self.assertTrue(any("labels" in line for line in wrong_labels), wrong_labels)
        other_suite = flaky_tests.problems(listing("SwiftHFRTests/QualityAlertActionModelTests/aPageChangeIsNeverCovered()  #1\n"))
        self.assertTrue(any("no function" in line for line in other_suite), other_suite)

    def test_a_duplicate_is_reported(self):
        first = flaky_tests.entries()[0][0]
        found = flaky_tests.problems(listing(f"{first}  #1\n{first}  #1\n"))
        self.assertTrue(any("twice" in line for line in found))

    def test_the_arguments_are_one_flag_per_entry(self):
        for mode in ("skip", "only"):
            out = subprocess.run([sys.executable, str(ROOT / "scripts/flaky_tests.py"), mode], capture_output=True, text=True, check=True)
            lines = out.stdout.splitlines()
            self.assertEqual(len(lines), len(flaky_tests.entries()))
            self.assertTrue(all(line.startswith(f"-{mode}-testing:SwiftHFRTests/") for line in lines))

    def test_ci_skips_in_the_required_step_and_runs_the_list_without_blocking(self):
        self.assertIn('flaky_tests.py skip', CI)
        self.assertIn('flaky_tests.py only', CI)
        self.assertIn("test-without-building", CI)
        quarantine = CI[CI.index("- name: Quarantined tests"):]
        self.assertIn("continue-on-error: true", quarantine.split("- name:")[1])
        self.assertNotIn("flaky_tests.py only", CI[:CI.index("- name: Quarantined tests")])


if __name__ == "__main__":
    unittest.main()

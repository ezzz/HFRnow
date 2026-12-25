"""Tests for the two parts of the app test suite (#2044): scripts/app_test_parts.py, its list and its use in ci.yml."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import app_test_parts  # noqa: E402

CI = (ROOT / ".github/workflows/ci.yml").read_text()


def listing(text):
    handle = tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False)
    handle.write(text)
    handle.close()
    return Path(handle.name)


def arguments(part):
    script = ROOT / "scripts/app_test_parts.py"
    return subprocess.run([sys.executable, str(script), part], capture_output=True, text=True, check=True).stdout.split()


class AppTestPartsTests(unittest.TestCase):
    def test_the_committed_list_is_valid_and_every_suite_exists(self):
        self.assertEqual(app_test_parts.problems(), [])

    def test_the_two_parts_are_complementary(self):
        only, skip = arguments("1"), arguments("2")
        self.assertTrue(only and all(a.startswith("-only-testing:SwiftHFRTests/") for a in only))
        self.assertTrue(all(a.startswith("-skip-testing:SwiftHFRTests/") for a in skip))
        self.assertEqual([a.split(":")[1] for a in only], [a.split(":")[1] for a in skip])

    def test_an_empty_list_is_refused(self):
        # With no `-only-testing` argument, part 1 would run the whole suite.
        with self.assertRaises(ValueError):
            app_test_parts.suites(listing("# nothing\n"))

    def test_an_unknown_suite_a_duplicate_and_a_test_name_are_reported(self):
        self.assertEqual(len(app_test_parts.problems(listing("NoSuchSuiteTests\n"))), 1)
        self.assertTrue(any("twice" in p for p in app_test_parts.problems(listing("A\nA\n"))))
        self.assertEqual(len(app_test_parts.problems(listing("Suite/test()\n"))), 1)

    def test_a_suite_with_a_quarantined_test_is_refused(self):
        suite = app_test_parts.suites()[0]
        quarantine = listing(f"SwiftHFRTests/{suite}/aTest()  #1\n")
        self.assertEqual(len(app_test_parts.problems(quarantine=quarantine)), 1)

    def test_part_1_gets_no_quarantine_argument(self):
        self.assertIn('if [ "$PART" = 2 ]; then list=$(python3 scripts/flaky_tests.py skip); fi', CI)

    def test_ci_runs_both_parts_and_the_required_check_waits_for_them(self):
        self.assertIn("part: [1, 2]", CI)
        self.assertIn('scripts/app_test_parts.py "$PART"', CI)
        required = CI[CI.index("\n  app:\n"):]
        self.assertIn("name: App build + tests (iOS 27 simulator)", required)
        self.assertIn("needs: [app-changes, app-tests]", required)
        self.assertIn('[ "$RESULT" = success ]', required)


if __name__ == "__main__":
    unittest.main()

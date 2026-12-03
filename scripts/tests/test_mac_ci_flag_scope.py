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


if __name__ == "__main__":
    unittest.main()

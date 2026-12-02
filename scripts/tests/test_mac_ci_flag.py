"""Tests of scripts/mac_ci_flag.py (#1637): the file switch of the Mac CI workaround, read from the checked-out commit."""
import io
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import mac_ci_flag as flag  # noqa: E402


class ParseTests(unittest.TestCase):
    def test_on_is_on(self):
        self.assertEqual(flag.parse("on"), "on")

    def test_trimmed_and_case_insensitive(self):
        for text in (" ON\n", "On", "on\r\n", "\n\t on \n\n"):
            self.assertEqual(flag.parse(text), "on", repr(text))

    def test_off_and_garbage_are_off(self):
        for text in ("off", "", "\n", "true", "1", "yes", "on # temporary", "on\noff", "onn", "of", "enabled"):
            self.assertEqual(flag.parse(text), "off", repr(text))

    def test_absent_file_is_off(self):
        self.assertEqual(flag.parse(None), "off")

    def test_non_text_is_off(self):
        self.assertEqual(flag.parse(b"\xff\xfe"), "off")


class FileTests(unittest.TestCase):
    def read(self, content):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "mac-ci-workaround"
            if content is not None:
                path.write_bytes(content)
            return flag.read_flag(path)

    def test_missing_file(self):
        self.assertEqual(self.read(None), "off")

    def test_on_file(self):
        self.assertEqual(self.read(b" ON\n"), "on")

    def test_undecodable_file(self):
        self.assertEqual(self.read(b"\xff\xfe"), "off")

    def test_directory_in_place_of_the_file_is_off(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(flag.read_flag(Path(d)), "off")

    def test_main_prints_the_job_output_line(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "mac-ci-workaround"
            for content, expected in ((None, "workaround=off\n"), ("on\n", "workaround=on\n"), ("off\n", "workaround=off\n")):
                if content is not None:
                    path.write_text(content)
                out = io.StringIO()
                with redirect_stdout(out):
                    self.assertEqual(flag.main([str(path)]), 0)
                self.assertEqual(out.getvalue(), expected)


if __name__ == "__main__":
    unittest.main()

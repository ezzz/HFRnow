"""Tests for scripts/parity_guard.py: code removed by the parity reset (#1911) cannot come back unnoticed."""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "parity_guard.py"
MANIFEST = ROOT / "scripts" / "parity_guard.json"


def entry(**overrides):
    base = {"issue": 1898, "reason": "Expérimental removed", "paths": [], "patterns": []}
    base.update(overrides)
    return base


class ParityGuardTests(unittest.TestCase):
    def check(self, files: dict, entries, git: bool = True, raw: bool = False) -> subprocess.CompletedProcess:
        """Run the guard on a tree; by default a git checkout, as in CI."""
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for name, text in files.items():
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                if isinstance(text, bytes):
                    path.write_bytes(text)
                else:
                    path.write_text(text, encoding="utf-8")
            manifest = Path(directory + ".guard.json")
            manifest.write_text(json.dumps(entries if raw else {"entries": entries}), encoding="utf-8")
            if git:
                subprocess.run(["git", "init", "-q", str(root)], check=True)
                subprocess.run(["git", "-C", str(root), "add", "-A"], check=True)
            try:
                return subprocess.run(
                    [sys.executable, str(SCRIPT), "--root", str(root), "--manifest", str(manifest)],
                    capture_output=True, text=True, check=False,
                )
            finally:
                manifest.unlink()

    def test_an_empty_list_passes(self):
        result = self.check({"App/A.swift": "struct A {}"}, [])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_a_removed_path_that_comes_back_fails_and_names_its_issue(self):
        result = self.check(
            {"App/SwiftHFR/Experimental/Dense/Rows.swift": "struct Rows {}"},
            [entry(paths=["App/SwiftHFR/Experimental/*"])],
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("App/SwiftHFR/Experimental/Dense/Rows.swift", result.stdout)
        self.assertIn("#1898", result.stdout)

    def test_a_path_outside_the_globs_passes(self):
        result = self.check({"App/SwiftHFR/Reader/Reader.swift": "struct Reader {}"}, [entry(paths=["App/SwiftHFR/Experimental/*"])])
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_a_removed_pattern_that_comes_back_fails_with_its_line(self):
        result = self.check(
            {"App/SwiftHFR/Reader/Reader.swift": "struct Reader {}\n// EXPERIMENTAL(dense, #903): replaces rows\n"},
            [entry(patterns=[{"regex": r"EXPERIMENTAL\(", "files": ["App/*.swift"]}])],
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("App/SwiftHFR/Reader/Reader.swift:2", result.stdout)

    def test_a_pattern_only_looks_at_its_files(self):
        result = self.check(
            {"docs/HISTORY.md": "EXPERIMENTAL(dense) was removed"},
            [entry(patterns=[{"regex": r"EXPERIMENTAL\(", "files": ["App/*.swift"]}])],
        )
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_an_entry_without_issue_or_reason_is_refused(self):
        for missing in ("issue", "reason"):
            bad = entry(paths=["App/X/*"])
            del bad[missing]
            result = self.check({}, [bad])
            self.assertEqual(result.returncode, 2, missing)
            self.assertIn(missing, result.stdout + result.stderr)

    def test_an_entry_that_forbids_nothing_is_refused(self):
        result = self.check({}, [entry()])
        self.assertEqual(result.returncode, 2)

    def test_a_regex_that_does_not_compile_is_refused(self):
        result = self.check({}, [entry(patterns=[{"regex": "(", "files": ["App/*.swift"]}])])
        self.assertEqual(result.returncode, 2)

    def test_accented_paths_are_checked_in_a_git_checkout(self):
        entries = [entry(paths=["App/Expérimental/*"], patterns=[{"regex": "Expérimental", "files": ["App/*.swift"]}])]
        files = {"App/Expérimental/Rows.swift": "struct Rows {}", "App/Sub/Réglages.swift": "// Expérimental\n"}
        for git in (True, False):
            result = self.check(files, entries, git=git)
            self.assertEqual(result.returncode, 1, (git, result.stdout))
            self.assertIn("App/Expérimental/Rows.swift", result.stdout)
            self.assertIn("App/Sub/Réglages.swift:1", result.stdout)

    def test_untracked_files_count_in_a_git_checkout(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            subprocess.run(["git", "init", "-q", str(root)], check=True)
            (root / "App").mkdir()
            (root / "App/Experimental.swift").write_text("x", encoding="utf-8")
            manifest = Path(directory + ".guard.json")
            manifest.write_text(json.dumps({"entries": [entry(paths=["App/Experimental.swift"])]}), encoding="utf-8")
            try:
                result = subprocess.run([sys.executable, str(SCRIPT), "--root", str(root), "--manifest", str(manifest)],
                                        capture_output=True, text=True, check=False)
            finally:
                manifest.unlink()
            self.assertEqual(result.returncode, 1, result.stdout)

    def test_matching_is_case_sensitive(self):
        result = self.check({"App/experimental/A.swift": "x"}, [entry(paths=["App/Experimental/*"])])
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_the_guard_s_own_files_are_not_checked(self):
        result = self.check(
            {"scripts/parity_guard.py": "EXPERIMENTAL(", "scripts/tests/test_parity_guard.py": "EXPERIMENTAL(",
             "scripts/parity_guard.json": "EXPERIMENTAL("},
            [entry(patterns=[{"regex": r"EXPERIMENTAL\(", "files": ["scripts/*"]}])],
        )
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_a_file_that_is_not_utf8_is_still_searched(self):
        result = self.check({"App/A.swift": b"// \xff EXPERIMENTAL(x)\n"},
                            [entry(patterns=[{"regex": r"EXPERIMENTAL\(", "files": ["App/*"]}])])
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("App/A.swift:1", result.stdout)

    def test_malformed_manifests_are_refused(self):
        cases = {
            "paths as a string": [entry(paths="App/X/A.swift")],
            "files as a string": [entry(patterns=[{"regex": "x", "files": "App/*"}])],
            "unknown key": [entry(path=["App/X/*"], patterns=[{"regex": "x", "files": ["App/*"]}])],
            "unknown pattern key": [entry(patterns=[{"regex": "x", "files": ["App/*"], "glob": "y"}])],
            "pattern without regex": [entry(patterns=[{"files": ["App/*"]}])],
            "pattern without files": [entry(patterns=[{"regex": "x"}])],
            "entry not an object": ["text"],
            "issue as text": [entry(issue="1898", paths=["App/X/*"])],
            "issue zero": [entry(issue=0, paths=["App/X/*"])],
            "a task key": [entry(task="x", paths=["App/X/*"])],
        }
        for name, entries in cases.items():
            result = self.check({}, entries)
            self.assertEqual(result.returncode, 2, f"{name}: {result.stdout}{result.stderr}")
            self.assertNotIn("Traceback", result.stderr, name)
        for name, manifest in {"entries as an object": {"entries": {}}, "no entries": {}, "a list": []}.items():
            result = self.check({}, manifest, raw=True)
            self.assertEqual(result.returncode, 2, f"{name}: {result.stdout}{result.stderr}")
            self.assertNotIn("Traceback", result.stderr, name)

    def test_the_repository_holds_nothing_the_reset_removed(self):
        result = subprocess.run(
            [sys.executable, str(SCRIPT), "--root", str(ROOT), "--manifest", str(MANIFEST)],
            capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()

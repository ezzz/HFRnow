"""Tests of scripts/ci_header_only.py: which Swift changes start no macOS job. A real repository per test: the diff is git's own."""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts/ci_header_only.py"
HEADER = "// SPDX-License-Identifier: X-1.0\n// Copyright © 2026 github.com/someone and others\n\n"
CODE = "import B\n\nlet a = 1\n"
SOURCE, MANIFEST, APP, DATA = "Packages/K/Sources/A.swift", "Packages/K/Package.swift", "App/Mon écran.swift", "Packages/K/data.json"


class HeaderOnlyTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.git("init", "-q")
        self.write(SOURCE, CODE)
        self.write(MANIFEST, "// swift-tools-version: 6.2\nimport PackageDescription\n")
        self.write(APP, "// Old comment\nlet b = 2\n")
        self.write(DATA, "{}\n")
        self.rebase()

    def git(self, *args):
        subprocess.run(["git", "-C", str(self.root), "-c", "user.name=t", "-c", "user.email=t@example.com",
                        "-c", "commit.gpgsign=false", *args], check=True, capture_output=True)

    def write(self, path, text):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(text.encode("utf-8"))  # as is: no newline translation

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "x", "--allow-empty")

    def rebase(self):
        self.commit()
        self.git("update-ref", "refs/remotes/origin/base", "HEAD")

    def run_script(self, base="origin/base"):
        self.commit()
        return subprocess.run([sys.executable, str(SCRIPT), base], cwd=self.root, capture_output=True, check=False)

    def paths(self):
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stderr)
        return set(result.stdout.decode("utf-8").splitlines())

    def test_a_header_is_left_out(self):
        self.write(SOURCE, HEADER + CODE)
        self.write(APP, HEADER + "// Old comment\nlet b = 2\n")
        self.write(MANIFEST, "// swift-tools-version: 6.2\n" + HEADER + "import PackageDescription\n")
        self.assertEqual(self.paths(), set())
        self.write(DATA, "[]\n")
        self.assertEqual(self.paths(), {DATA})

    def test_any_other_change_is_kept(self):
        for name, text in {
            "code next to the header": HEADER + CODE.replace("1", "2"),
            "code inside the header": "// SPDX-License-Identifier: X\nlet c = 3\n" + CODE,
            "another comment": "// x\n" + CODE,
            "code after a bare carriage return": "// Copyright © 2026 x\rlet c = 3\n" + CODE,
            "a block comment": "/* x */\n" + CODE,
            "a header lower down": "import B\n" + HEADER + "let a = 1\n",
            "a line removed": HEADER + "\nlet a = 1\n",
            "code that looks like a file name": "++ b/x\n" + CODE,
        }.items():
            with self.subTest(name):
                self.write(SOURCE, text)
                self.assertEqual(self.paths(), {SOURCE})

    def test_the_tools_version_stays_first(self):
        self.write(MANIFEST, HEADER + "// swift-tools-version: 6.2\nimport PackageDescription\n")
        self.assertEqual(self.paths(), {MANIFEST})

    def test_only_real_manifests_take_it_after_line_1(self):
        for name, kept in (("Package@swift-6.3.swift", False), ("PackageList.swift", True)):
            with self.subTest(name):
                path = f"Packages/K/{name}"
                self.write(path, 'let a = """\nb\n"""\n')
                self.rebase()
                self.write(path, 'let a = """\n' + HEADER + 'b\n"""\n')
                self.assertEqual(self.paths(), {path} if kept else set())

    def test_new_deleted_and_other_files_are_kept(self):
        self.write("Packages/K/Sources/New.swift", HEADER)
        self.write(DATA, HEADER + "{}\n")
        (self.root / APP).unlink()
        (self.root / SOURCE).chmod(0o755)
        self.assertEqual(self.paths(), {"Packages/K/Sources/New.swift", DATA, APP, SOURCE})

    def test_a_failing_git_fails(self):
        self.assertNotEqual(self.run_script("origin/missing").returncode, 0)

    def test_ci_yml_uses_it(self):
        workflow = (ROOT / ".github/workflows/ci.yml").read_text(encoding="utf-8")
        job = workflow.split("\n  app-changes:\n", 1)[1].split("\n  app-tests:\n", 1)[0]
        self.assertIn('changed=$(python3 scripts/ci_header_only.py "origin/$BASE_REF")\n', job)


if __name__ == "__main__":
    unittest.main()

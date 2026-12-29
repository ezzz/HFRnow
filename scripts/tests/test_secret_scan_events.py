"""The secret scan runs once on a pull request's head: a push starts it on dev-swift only (#2089)."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class SecretScanEventsTests(unittest.TestCase):
    def test_a_push_to_a_branch_starts_no_second_scan(self):
        lines = (ROOT / ".github/workflows/secrets.yml").read_text(encoding="utf-8").splitlines()
        events = [line for line in lines[lines.index("on:") + 1:lines.index("permissions:")]
                  if line.strip() and not line.strip().startswith("#")]
        self.assertEqual(events, ["  push:", "    branches: [dev-swift]", "  pull_request:", "  workflow_dispatch:"])


if __name__ == "__main__":
    unittest.main()

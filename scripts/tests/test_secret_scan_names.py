"""The secret scan runs on a push and on a pull request, on the same head: each run keeps a check name of its own (#2089)."""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
NAME = re.compile(r"name: \$\{\{ github\.event_name == '(\w+)' && '(\w+)' \|\| format\('(\w+) \(\{0\}\)', github\.event_name\) \}\}")


class SecretScanNamesTests(unittest.TestCase):
    def test_only_the_pull_request_run_has_the_required_name(self):
        workflow = (ROOT / ".github/workflows/secrets.yml").read_text(encoding="utf-8")
        found = NAME.findall(workflow)
        self.assertEqual(found, [("pull_request", "gitleaks", "gitleaks")])

    def test_the_ruleset_requires_that_name(self):
        ruleset = json.loads((ROOT / ".github/rulesets/dev-swift.json").read_text(encoding="utf-8"))
        required = [check["context"] for rule in ruleset["rules"] if rule["type"] == "required_status_checks"
                    for check in rule["parameters"]["required_status_checks"]]
        self.assertIn("gitleaks", required)


if __name__ == "__main__":
    unittest.main()

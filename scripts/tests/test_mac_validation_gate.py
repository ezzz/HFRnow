"""Tests of scripts/mac_validation_gate.py (#1632): no network, the statuses answer is scripted."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import mac_validation_gate as gate  # noqa: E402

SHA = "a" * 40
CTX = "app-tests/mac"


def st(state, context=CTX, created="2026-12-02T10:00:00Z", ident=1, login="francoisgn"):
    return {"context": context, "state": state, "created_at": created, "id": ident, "creator": {"login": login}}


def pages(*chunks):
    return lambda n: chunks[n - 1] if n <= len(chunks) else []


class GateTests(unittest.TestCase):
    def test_success_passes(self):
        self.assertTrue(gate.check(SHA, CTX, pages([st("success")]))[0])

    def test_no_status_fails_with_the_message(self):
        ok, message = gate.check(SHA, CTX, pages([]), pr="1608")
        self.assertFalse(ok)
        self.assertEqual(message, f"no Mac validation for {SHA}: run scripts/mac-ci.sh 1608 --post")

    def test_other_context_never_counts(self):
        self.assertFalse(gate.check(SHA, CTX, pages([st("success", context="ci/other")]))[0])

    def test_newest_status_wins(self):
        newer_failure = [st("failure", created="2026-12-02T11:00:00Z", ident=2),
                         st("success", created="2026-12-02T10:00:00Z", ident=1)]
        self.assertFalse(gate.check(SHA, CTX, pages(newer_failure))[0])
        newer_success = [st("success", created="2026-12-02T11:00:00Z", ident=2),
                         st("failure", created="2026-12-02T10:00:00Z", ident=1)]
        self.assertTrue(gate.check(SHA, CTX, pages(newer_success))[0])

    def test_created_at_orders_before_id(self):
        rows = [st("failure", created="2026-12-02T11:00:00Z", ident=1),
                st("success", created="2026-12-02T10:00:00Z", ident=2)]
        self.assertFalse(gate.check(SHA, CTX, pages(rows))[0])

    def test_pending_and_error_fail(self):
        for state in ("pending", "error", "failure"):
            self.assertFalse(gate.check(SHA, CTX, pages([st(state)]))[0], state)

    def test_not_a_full_sha_is_refused_before_any_fetch(self):
        def boom(_):
            raise AssertionError("fetched")
        for bad in ("", "main", "abc123", "A" * 40, SHA + "0", None):
            self.assertFalse(gate.check(bad, CTX, boom)[0], bad)

    def test_the_success_is_found_on_a_later_page(self):
        full = [st("success", context="ci/other", ident=i) for i in range(gate.PAGE_SIZE)]
        self.assertTrue(gate.check(SHA, CTX, pages(full, [st("success")]))[0])

    def test_malformed_rows_are_ignored(self):
        self.assertFalse(gate.check(SHA, CTX, pages([None, "x", {}]))[0])

    def test_status_of_another_account_never_counts(self):
        ok, message = gate.check(SHA, CTX, pages([st("success", login="someone-else")]), pr="1608")
        self.assertFalse(ok)
        self.assertIn("scripts/mac-ci.sh 1608 --post", message)

    def test_status_without_a_creator_never_counts(self):
        for row in ({**st("success"), "creator": None}, {k: v for k, v in st("success").items() if k != "creator"},
                    {**st("success"), "creator": {}}, {**st("success"), "creator": "francoisgn"}):
            self.assertFalse(gate.check(SHA, CTX, pages([row]))[0], row)

    def test_login_must_match_exactly(self):
        for login in ("FrancoisGN", "francoisgn2", "ezzz", "francoisgn[bot]", ""):
            self.assertFalse(gate.check(SHA, CTX, pages([st("success", login=login)]))[0], login)

    def test_foreign_newer_success_does_not_hide_the_mac_failure(self):
        rows = [st("success", created="2026-12-02T11:00:00Z", ident=2, login="someone-else"),
                st("failure", created="2026-12-02T10:00:00Z", ident=1)]
        ok, message = gate.check(SHA, CTX, pages(rows))
        self.assertFalse(ok)
        self.assertIn("newest app-tests/mac on this sha is failure", message)

    def test_foreign_newer_failure_does_not_hide_the_mac_success(self):
        rows = [st("failure", created="2026-12-02T11:00:00Z", ident=2, login="someone-else"),
                st("success", created="2026-12-02T10:00:00Z", ident=1)]
        self.assertTrue(gate.check(SHA, CTX, pages(rows))[0])

    def test_the_allowlist_is_the_operator_account_only(self):
        self.assertEqual(gate.ALLOWED_CREATORS, ("francoisgn",))


if __name__ == "__main__":
    unittest.main()

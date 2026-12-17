# Docs tooling

Python standard library only.

| Script | Who runs it | What it does |
|---|---|---|
| `check_legacy_pointers.py` | CI (Docs consistency), anyone | Checks that each `// Port of <path> (<Symbol> :a-b, lines c-d, …) @ <sha>` header of `App/` finds its symbol in lines a-b of `git show <sha>:<path>` (#1252); see below |
| `export-app-changelog.py` | anyone, before a build (`--check` reports a stale copy) | Exports the "Résumé (FR)" column of `docs/CHANGELOG-LEGACY.md` to `App/SwiftHFR/Resources/changelog-v1.json`, the "Nouveautés" screen of the app ([LOT-120](../../docs/lots/LOT-120-maintenance-about.md)); not wired into CI |

## The legacy-pointer check

`python3 tooling/docs/check_legacy_pointers.py [--root App] [--fetch]` reads every `//` comment block (not `///`) of every `.swift` file under `App/`; a pointer may wrap over several lines, and a failure is reported at the block's first line. A header may name several files (`A (…) and B (…) @ sha`): each file's items are checked against its own path. For each `Port of <path> (<items>) @ <sha>` it checks the items of one shape: a symbol followed by a range (`Symbol :a-b`, `Symbol a-b`) or `lines a-b` after an item that ends in an identifier that looks like code (camelCase, PascalCase, or in backticks): `icon Picker, lines 411-416` names `Picker`, after prose (`the creation alert, lines 1-3`) the range is unchecked. The symbol (last component of `A.b`, as a whole word; `Class.method :a-b` is checked only when that component is camelCase or PascalCase, or the item is in backticks) must appear in lines a-b of `git show <sha>:<path>`; a range past the end of the file is wrong too. Output: `file:line: path a-b @ sha: <reason>` per wrong pointer, then `N checked, M unchecked, K wrong`; exit 1 only when some pointer is wrong.

- **Unchecked, never failed**: a header with two shas (`@ a and @ b`) is checked against the first one only; an item with no range, a bare `:a-b` after a list (`A, B, :a-b`: the range may cover the group), a range written against another file (`Common.swift:108-110`), a header whose sha git cannot read, a `///` doc comment, a `Port of` that does not parse (no path with parentheses, or no `@ sha`). The first format is the `// Port of` header; other pointer formats (AGENTS.md §4's `file.swift (Symbol) @ sha` in prose, lot specs) are not read yet.
- **Why**: the sha moves with the legacy reference (AGENTS.md §2), the lines do not; a pointer written at `2440d79` and kept under `87fe0d1c` points at other code (#1197).
- `--fetch` runs `git fetch origin legacy/duo-inner-cover` (the shas of AGENTS.md §2 are its ancestors; no full checkout needed). CI uses it; a failed fetch, or nothing checked at all, prints a `::warning::` (CI annotation) but the check passes: offline or without access every pointer is unchecked, so run it with `--fetch` on your machine to see real results.
- Tests: `scripts/tests/test_check_legacy_pointers.py` (the icon picker pointer as it was before #1197, `lines 360-365`, is wrong; `411-416, applyIconSelection 221-231` passes).

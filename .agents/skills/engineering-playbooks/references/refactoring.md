# Safe Refactoring Playbook

Use for behavior-preserving structural improvements (module decomposition, dead-code removal, boundary cleanup, dependency inversion). Never mix behavioral changes into a refactor commit.

## 1. Pre-Flight Invariants

- **Behavior Lock:** Identify existing tests covering the target. If coverage is missing, write characterization tests *first* and verify they pass before changing structure.
- **Public Contract:** List external APIs, CLI flags, file formats, exit codes, and error contracts that must stay byte-for-byte or contract-identical.
- **Security Invariants:** Confirm validation, auth checks, least-privilege bounds, and redaction remain intact after moving code.

## 2. Execution Steps

1. **Baseline Run:** Run L1 verify + test suite; record exact pass counts and exit `0`.
2. **Plan Small Seams:** Break the refactor into reversible, atomic steps (extract -> route -> remove dead path). Avoid repo-wide rewrites.
3. **Separate Commits:** Commit characterization tests separately from structural moves (`test:` vs `refactor:`), and never fold formatting sweeps into logic edits.
4. **Re-Verify After Each Step:** Run tests after every atomic step; revert or fix immediately on unexpected behavior drift.
5. **Diff Audit:** Inspect `git diff` to confirm zero unintended behavioral changes, secret exposure, or missing 3-line SPDX headers on new source files.

## 3. Compact Task Brief Template

```text
Playbook: Safe Refactoring
Target Scope: <files / modules>
Out of Scope: <explicit exclusions>
Immutable Contracts: <APIs, schemas, CLI flags, exit codes>
Characterization Coverage: <existing tests or new tests to add first>
Atomic Steps:
  1. <step + check>
  2. <step + check>
Rollback: <git revert / branch drop>
```

## 4. Exit Checklist

- [ ] External behavior and security invariants unchanged.
- [ ] All pre-existing and characterization tests pass without skipped assertions.
- [ ] No new dependencies added without `GPL-3.0-or-later` license verification.
- [ ] L1 verify + L2 `auditor` report `0` Blockers.

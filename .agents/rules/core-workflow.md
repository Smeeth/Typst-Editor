---
trigger: always_on
description: Enforces triage-aware discovery, approval before coding, checkbox discipline, and minimal scope.
---

# Core Workflow

1. **Triage & Discovery:** Classify Tier 0/1/2 first. For Tier 1/2, read `docs/context.md`, `docs/specs.md`, and `docs/task_on_hand.md` before proposing work; ask unanswered scope/security questions in one bundled set.
2. **Approval Gate:** Present a concrete plan (files + checks) and await explicit approval before non-trivial edits.
3. **Checkbox Discipline:** Track active steps in `docs/task_on_hand.md` (`- [ ]` / `- [x]`) only after concrete verification; log blockers immediately.
4. **Minimal Scope:** Edit only approved in-scope files; log unrelated debt as follow-ups in `docs/task_on_hand.md`.

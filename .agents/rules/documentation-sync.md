---
trigger: model_decision
description: Activate on requirement, architecture, threat-model, roadmap, task-state, or handoff changes to keep docs/ synced.
---

# Documentation Sync Invariants

- `docs/context.md`: update only on mission, scope, stack, or trust-boundary shifts.
- `docs/specs.md`: update whenever `FR-*`, `NFR-*`, or `SEC-*` criteria change.
- `docs/architecture.md`: update when crate boundaries, Typst integration, editor/LSP, or platform strategy change.
- `docs/threat_model.md`: update when new attack vectors, IPC commands, capabilities, or external parsers enter scope.
- `docs/roadmap.md`: update milestone status and work-package acceptance state only after verification.
- `docs/adr/NNNN-*.md`: immutable architectural decisions; supersede via `Superseded by ADR-NNNN` (skill: `.agents/skills/write-adr/SKILL.md`).
- `docs/task_on_hand.md`: prune completed noise; keep active task, branch, blockers, open checkboxes, and next step.
- `docs/development_log.md`: strictly append-only; `<= 3` lines per entry (skill: `.agents/skills/session-handoff/SKILL.md`).

---
name: engineering-playbooks
description: >-
  On-demand playbooks for refactoring, performance investigation, and
  systematic debugging. Skip for greenfield discovery or formatting.
---

# Engineering Playbooks (On-Demand)

Select **only** the matching playbook reference below so unrelated checklists stay out of context. Enforce `Security > Performance > Usability` throughout.

## Playbook Routing

| Scenario | Load Reference |
| :--- | :--- |
| Reproducible bug investigation and root-cause fix | [references/debugging.md](./references/debugging.md) |
| Behavior-preserving structural cleanup or decomposition | [references/refactoring.md](./references/refactoring.md) |
| Latency, throughput, memory, or CPU bottleneck analysis | [references/performance-investigation.md](./references/performance-investigation.md) |

## Shared Execution Protocol

1. **Read Baseline & Scope:** Load `docs/context.md`, `docs/specs.md`, and `docs/task_on_hand.md` plus target files only.
2. **Load One Reference:** Read the selected playbook file and fill its compact request brief (baseline, invariants, stop conditions, rollback).
3. **Approval Gate:** Present the concrete step-by-step plan (or instantiate `docs/prp/0000-template.md` for Tier-2 work) and obtain explicit user approval before editing code.
4. **Isolate & Execute Atomically:** Work in `.worktrees/<task>` via `.agents/skills/worktree-task/SKILL.md`; separate tests, refactors, and behavioral edits into atomic Conventional Commits.
5. **ADR Check:** Record lasting boundary or stack changes via `.agents/skills/write-adr/SKILL.md`.
6. **Verify (3-Layer Gate):** Run `.agents/skills/audit-and-verify/SKILL.md` (L1 scripts + tests, L2 `auditor` incl. `GPL-3.0-or-later`, L3 human sign-off).

## Exit Criteria

- [ ] Baseline failure/metrics or characterization tests recorded before edits.
- [ ] Security invariants and `GPL-3.0-or-later` compatibility preserved.
- [ ] L1 checks/tests and L2 `auditor` passed (`0` Blockers).
- [ ] `docs/task_on_hand.md` and `docs/development_log.md` synced cleanly.

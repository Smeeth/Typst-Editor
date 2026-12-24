---
name: discover-and-spec
description: >-
  Runs structured requirement discovery, clarifies scope, threat bounds, and
  acceptance criteria, and updates docs/context.md, docs/specs.md, and docs/prp/.
  Activate for new projects, features, ambiguous requirements, or scope shifts.
  Do not use for typo fixes or status updates without requirement changes.
---

# Discover & Spec

Structure **Discover** and **Spec** before coding so zero silent assumptions enter code.

## Steps

1. **Read Baseline:** Load `docs/context.md`, `docs/specs.md`, `docs/task_on_hand.md`, and relevant files in `docs/adr/`.
2. **Clarify Gaps:** Identify open questions ordered by `Security > Performance > Usability` (full checklist: [references/discovery-questions.md](./references/discovery-questions.md)). Ask **one bundled set** (max 5–7 crisp questions, with recommended defaults) and wait for answers.
3. **Update Living Docs:**
   - `docs/context.md`: Update only if mission, scope, non-goals, stack, or threat model changed.
   - `docs/specs.md`: Add/update requirements with IDs (`FR-NNN`, `NFR-NNN`, `SEC-NNN`) and testable acceptance criteria.
   - `docs/prp/NNNN-<kebab-title>.md`: For medium/large tasks, instantiate `docs/prp/0000-template.md`.
   - `docs/task_on_hand.md`: Record active task, checkbox plan, and remaining blockers.
4. **ADR Check:** For lasting architectural, stack, or security decisions, invoke `.agents/skills/write-adr/SKILL.md`.

## Exit Criteria

- [ ] No critical requirement or threat boundary remains unverified.
- [ ] Every new requirement in `docs/specs.md` has an ID and pass/fail acceptance criteria.
- [ ] Security, failure, and `GPL-3.0-or-later` license constraints are explicit.
- [ ] User approved the plan/PRP before implementation begins.

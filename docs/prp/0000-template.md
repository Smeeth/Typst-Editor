# PRP-NNNN: `<Task Title>`

> Instantiate as `docs/prp/NNNN-<kebab-title>.md` for medium/large tasks.

- **Status:** `Draft` *(Draft | Approved | In Progress | Verified | Done)*
- **Date:** `YYYY-MM-DD`
- **Spec IDs:** `<FR-NNN, SEC-NNN, NFR-NNN>`
- **ADRs:** `<docs/adr/NNNN-*.md>`
- **Branch / Worktree:** `<type/slug -> .worktrees/slug>`

## 1. Objective & Non-Goals

- **Goal:** `<2-3 crisp sentences describing problem and verifiable end state>`
- **Out of Scope:** `<Explicit exclusions>`

## 2. Relevant Context (On-Demand Only)

- `docs/context.md`, `docs/specs.md` (`<IDs>`), `docs/threat_model.md`
- `<Target source/config files>`

## 3. Constraints (`Security > Performance > Usability`)

- **Security & Sandbox:** `<VFS jail, Tauri capabilities/CSP, zero telemetry, offline-first, input validation>`
- **License & Brand:** `<GPL-3.0-or-later compatibility, Apache-2.0 NOTICE, Typst Brand Guidelines>`
- **Performance & OS:** `<Async/off-UI thread, bounded caches; Windows/macOS/Linux impact>`
- **Immutable Contracts:** `<typst-editor-core purity, IPC DTOs, public APIs>`

## 4. Atomic Implementation Plan

1. `<Step 1 — files + verifiable output>`
2. `<Step 2 — tests + doc updates>`

## 5. Acceptance & Verification Criteria

- [ ] Happy path verified
- [ ] Invalid/traversal/edge inputs fail closed safely
- [ ] L1: `./scripts/verify.sh` or `pwsh -File ./scripts/verify.ps1` (incl. Rust/Frontend/Tauri checks) exited `0`
- [ ] L2: `.agents/agents/auditor/agent.md` reported `0` Blockers (incl. `GPL-3.0-or-later` check)
- [ ] Docs synced (`docs/specs.md`, `docs/threat_model.md`, pruned `docs/task_on_hand.md`, `<= 3`-line `docs/development_log.md`)

## 6. Risks & Rollback

- **Risks:** `<Key risks>`
- **Rollback:** `<Clean revert steps>`

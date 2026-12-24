---
name: worktree-task
description: >-
  Creates, inspects, and removes isolated Git worktrees under .worktrees/<task>
  via scripts/worktree.sh (Linux/WSL2) or scripts/worktree.ps1 (PowerShell 7+).
  Activate before any feature, bugfix, or experiment modifying repository files.
  Do not use for read-only analysis or research without file edits.
---

# Isolated Worktree Task Workflow

Keep `main` clean by isolating all edits inside `.worktrees/<task-name>`.

## Dual-OS Shell Routing

Detect active shell first:

- **Linux / WSL2 (`bash`):** `./scripts/worktree.sh`
- **Windows PowerShell 7+ (`pwsh`):** `pwsh -File ./scripts/worktree.ps1`

## Steps

1. **Pick Names:**
   - Task name: `^[a-z0-9][a-z0-9._-]{0,63}$` (no `..`, `/`, or spaces).
   - Branch: `<type>/<task-name>` (default `task/<task-name>`).
2. **Create Worktree:**
   - Linux/WSL2: `./scripts/worktree.sh create <task> [branch] [base-ref]`
   - PowerShell 7+: `pwsh -File ./scripts/worktree.ps1 create <task> [branch] [base-ref]`
   - Record active branch and `.worktrees/<task>` in `docs/task_on_hand.md`.
3. **Implement & Verify Isolated:**
   - Perform all edits and atomic Conventional Commits inside `.worktrees/<task>`.
   - Run the OS verify script inside the worktree before merge prep.
4. **Clean Up (Post-Approval):**
   - Inspect status (`status <task>`).
   - After merge/PR, remove cleanly (`remove <task>`). Never pass `--force` / `-Force` on dirty worktrees without explicit user approval.
   - Update `docs/task_on_hand.md` via `.agents/skills/session-handoff/SKILL.md`.

## Exit Criteria

- [ ] Primary `main` checkout stayed unmodified during development.
- [ ] `list` shows only active worktrees; merged worktrees are pruned.

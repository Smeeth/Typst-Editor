---
trigger: model_decision
description: Activate for Git branches, worktrees, commits, or merges. Skip for read-only git inspection.
---

# Git & Worktree Invariants

- Never develop Tier 1/2 changes on `main`; isolate in `.worktrees/<task>` (skill: `.agents/skills/worktree-task/SKILL.md`).
- Branch names: `<type>/<short-kebab-title>` (`feat/`, `fix/`, `security/`, `docs/`, `refactor/`, `test/`, `chore/`).
- Use atomic Conventional Commits (`.gitmessage`); inspect `git status` and `git diff --staged` before committing; never force-push shared history.

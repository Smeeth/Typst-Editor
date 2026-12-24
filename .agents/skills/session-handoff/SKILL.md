---
name: session-handoff
description: >-
  Prunes and updates docs/task_on_hand.md and appends a <=3-line append-only
  entry to docs/development_log.md for clean session or LLM handoffs. Activate
  at session end, before /compact, or on task switch. Do not use mid-edit before
  reaching a coherent checkpoint.
---

# Session Handoff & State Persistence

Preserve exact state across sessions and models while enforcing strict token hygiene.

## Steps

1. **Inspect Real State:** Run `git status --short`, `git log -n 5 --oneline`, active worktree `list`, and note last L1/L2 verification outcome.
2. **Prune & Rewrite `docs/task_on_hand.md`:**
   - Remove finished history and completed noise so the file stays compact.
   - Keep only: active task + spec/PRP ref, branch/worktree, open checkboxes, open blockers, last L1/L2 status, and the exact next concrete action.
3. **Append to `docs/development_log.md` (Strictly Append-Only, `<= 3` Lines):**
   - Never edit, reorder, or delete prior entries.
   - Append at EOF in `<= 3` lines total:

     ```markdown
     - **YYYY-MM-DD — `<title>`:** <what changed & why>.
       **Verify:** <L1/L2 commands & verdict>. **Refs:** <paths/ADR/PRP>.
     ```

4. **Emit Handoff Brief:** Output 3–5 terse bullets (state, blockers, next step); suggest `/compact` if context is large.

## Exit Criteria

- [ ] `docs/task_on_hand.md` matches real working-tree/Git state and is free of completed noise.
- [ ] `docs/development_log.md` grew strictly by appending `<= 3` lines.
- [ ] Zero secrets or tokens written to docs.

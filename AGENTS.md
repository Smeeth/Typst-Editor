# AGENTS.md — Cross-Platform Typst Editor (Tauri v2)

Offline-first, zero-telemetry Typst editor (`crates/typst-editor-core` + `src-tauri` + `frontend`), `GPL-3.0-or-later`, dual-forge (GitHub + Codeberg), dual-OS (WSL2 + PowerShell 7+). **Priority:** `Security > Performance > Usability`. Zero-Trust for untrusted `.typ` files & WebView IPC; follow Typst Brand Guidelines.

## Risk Triage

- **Tier 0** (trivial typo/comment/docs polish, zero behavioral/security impact): L1 verify only; no PRP or L2 subagent required.
- **Tier 1** (scoped feature or local bugfix): concise plan, isolated worktree, L1 + focused L2 audit.
- **Tier 2** (security, Tauri capabilities/CSP/IPC, `typst-editor-core` trust boundaries, new deps/licenses, CI/infra, architecture): full 6-phase loop + `.agents/skills/antigravity-orchestration/SKILL.md`.

## Mandatory 6-Phase Loop (Tier 1 / Tier 2)

1. **Discover:** `.agents/skills/discover-and-spec/SKILL.md`.
2. **Spec / ADR:** Update @docs/specs.md, @docs/prp/, and @docs/adr/ (`.agents/skills/write-adr/SKILL.md`).
3. **Isolate:** Work in `.worktrees/<task>` (`.agents/skills/worktree-task/SKILL.md`), never on `main`.
4. **Implement:** Code after plan approval; atomic Conventional Commits; update @docs/task_on_hand.md.
5. **Verify (3-Layer Gate):** L1 script + tests -> L2 `.agents/agents/auditor/agent.md` (`.agents/skills/audit-and-verify/SKILL.md`) -> L3 human merge approval.
6. **Handoff:** `.agents/skills/session-handoff/SKILL.md`.

## Shell Routing (Dual-OS)

- **Linux / WSL2 (`bash`):** `./scripts/verify.sh`, `./scripts/worktree.sh`
- **Windows PowerShell 7+ (`pwsh`):** `pwsh -File ./scripts/verify.ps1`, `pwsh -File ./scripts/worktree.ps1`

## On-Demand Pointers (`docs/` & `/learn`)

Load selectively: @docs/context.md | @docs/specs.md | @docs/architecture.md | @docs/threat_model.md | @docs/roadmap.md | @docs/task_on_hand.md | @docs/development_log.md | @docs/adr/ | @docs/prp/. Persist lessons via `/learn` into `.agents/rules/` or `.agents/skills/`. **Hard stop** on missing/conflicting specs, secret/IPC/path-traversal or `GPL-3.0-or-later` violations, destructive ops, or failed L1/L2.

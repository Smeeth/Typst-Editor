---
name: audit-and-verify
description: >-
  Executes the risk-tiered 3-layer gate: verify scripts plus Rust/Frontend/Tauri
  checks (L1), fresh-context auditor review (L2), and human approval summary (L3).
---

# Audit & Verify (3-Layer Gate)

Enforce risk-tiered verification before merge or handoff.

## Dual-OS Shell Routing

- **Linux / WSL2 (`bash`):** `./scripts/verify.sh` (plus `./tests/test_scripts.sh` when scripts/hooks changed)
- **Windows PowerShell 7+ (`pwsh`):** `pwsh -File ./scripts/verify.ps1` (plus `./tests/test_scripts.ps1` when scripts/hooks changed)

## Steps

### Layer 1 — Deterministic Checks (All Tiers)

1. Run the OS-appropriate verify script (automatically invokes Rust `fmt`/`clippy`/`test`/`deny`, Frontend `typecheck`/`lint`/`test`/`license`, and Tauri capability/CSP checks once present in M0+).
2. Inspect exact exit code and output. Non-zero exit = **Blocker**; fix and re-run cleanly.
3. **Tier 0** (trivial typo/comment/docs polish with zero behavioral/security impact) finishes here.

### Layer 2 — Independent Fresh-Context Audit (Tier 1 & Tier 2)

1. Gather scope: `git status --short` and full diff (`git diff` or `git diff main...HEAD`).
2. Invoke `.agents/agents/auditor/agent.md` with fresh context (or, inside a Tier-2 `/swarm` session, pin a **Cross-Model Claude Auditor** per `.agents/skills/antigravity-orchestration/references/claude-swarm-protocol.md`), passing diff, changed files, L1 results, `docs/specs.md` IDs, `docs/threat_model.md`, active PRP/ADRs, and added Cargo/npm/asset licenses (`GPL-3.0-or-later`; `GPL-2.0-only`, SSPL, Source-Available, Non-Commercial = **Blocker**).
3. Fallback (if subagent unavailable): apply [references/audit-rubric.md](./references/audit-rubric.md) strictly.
4. Fix every **Blocker** and re-run L1 + L2. Fix or explicitly justify **Warnings**.

### Layer 3 — Human Approval Summary (Tier 1 & Tier 2)

Present changed files, exact L1 commands + exit codes, L2 verdict (`0` Blockers), license/brand status, `docs/` sync, and rollback/risk notes. Merge to `main` only after explicit human sign-off.

## Exit Criteria

- [ ] L1 verify script and applicable stack checks exited `0`.
- [ ] For Tier 1/2: L2 auditor returned `0` open Blockers and human approval received before merge.

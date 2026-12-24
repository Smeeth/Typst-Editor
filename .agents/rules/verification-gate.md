---
trigger: model_decision
description: Activate before commits, merges, or completion to enforce the risk-tiered 3-layer gate.
---

# Verification Gate Invariants

- **Tier 0:** L1 `scripts/verify.*` must exit `0`.
- **Tier 1 / Tier 2:** Mandatory L1 (`scripts/verify.*` + applicable checks exit `0`) -> L2 fresh-context `.agents/agents/auditor/agent.md` (`0` Blockers, incl. `GPL-3.0-or-later`) -> L3 human sign-off before merge.
- **Stack Gates (once introduced in M0+):** Rust (`cargo fmt --all -- --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo test --workspace`, `cargo deny check`), Frontend (`pnpm` typecheck, lint, test, lockfile license check), and Tauri capability/CSP review.
- Follow procedure in `.agents/skills/audit-and-verify/SKILL.md`.

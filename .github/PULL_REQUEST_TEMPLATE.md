# Pull Request

## Summary

<!-- Concise description of what changed and why. -->

- **Related Spec / ADR / WP:** `docs/specs.md#<ID>`, `docs/adr/<NNNN>`, `docs/roadmap.md#<WP>`
- **Risk Tier:** `Tier 0` | `Tier 1` | `Tier 2`

## Verification Checklist (`Security > Performance > Usability`)

- [ ] **Layer 1:** `./scripts/verify.sh` or `pwsh -File ./scripts/verify.ps1` (plus applicable Rust/Frontend/Tauri checks) exited `0`
- [ ] **Layer 2 (Tier 1/2):** Fresh-context `.agents/agents/auditor/agent.md` reported `0` open Blockers
- [ ] **Security & Isolation:** No secrets, no path-traversal/symlink escapes, no over-broad Tauri capabilities or weakened CSP, zero telemetry/external origins
- [ ] **License & Brand (`GPL-3.0-or-later`):** New deps/assets are GPLv3+-compatible (Apache-2.0 `NOTICE` preserved; no `GPL-2.0-only`, SSPL, Source-Available, Non-Commercial); Typst Brand Guidelines respected
- [ ] **SPDX Headers:** New source/script files start with the 3-line header (`#` scripts/tests, `//` Rust/TS/JS)
- [ ] **Docs Sync:** Updated `docs/specs.md`, `docs/threat_model.md`, pruned `docs/task_on_hand.md`, and appended `<= 3` lines to `docs/development_log.md` as needed

## Risks & Rollback

<!-- Key risks and minimal revert steps. -->

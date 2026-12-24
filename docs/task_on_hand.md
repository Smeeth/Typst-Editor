# Active Task (`docs/task_on_hand.md`)

> Prune completed noise at every handoff. Keep only active state, open blockers, remaining steps, and next action.

- **Task:** Milestone M1 (`M1-WP1`–`WP6`) + `M0-WP4` CI Activation — Split-View Offline Typst Editor
- **Status:** `L1 + L2 PASS — Staged, Awaiting User Live Test & Signed Commit`
- **Branch / Worktree:** `feat/m1-split-view-mvp` (`.worktrees/m1-split-view-mvp`, branched from `main` at `2587159`)
- **Refs:** `docs/roadmap.md`, `docs/specs.md` (`SEC-002`–`005`, `FR-002`–`003`, `NFR-004`), `docs/adr/0001`–`0004`, `THIRD_PARTY_NOTICES.md`

## Open Checkboxes

- [x] M0 (`2587159`) fast-forward merged into `main` and `.worktrees/m0-foundation` removed
- [x] `M1-WP1`–`WP3`: `typst 0.15.1` offline core (`vfs.rs` single-handle bounded reads, `overlay.rs`, `limits.rs` pixel/tile/timeout/WASM caps, `diagnostics.rs`, `fonts.rs`, `world.rs` `.wasm` default-deny, `render.rs`, `worker.rs` mutex-coordinated watchdog + `catch_unwind`, `tests/core_pipeline.rs`)
- [x] `M1-WP4`: Tauri v2 native Open/Save dialogs (`spawn_blocking`), atomic saves (PID+counter+Unix perms), binary `Response` PNG preview, strict `csp`/`devCsp` (`img-src 'self' blob:`, `frame-ancestors 'none'`), monotonicity guards
- [x] `M1-WP5`–`WP6`: CodeMirror 6 editor in `ShadowRoot` (`adoptedStyleSheets` under `style-src 'self'`), Typst `StreamLanguage` highlighter, entry-scoped diagnostics + clickable drawer, debounce cancel on switch, lazy PNG Blob viewport (`38/38` npm deps GPLv3+-compatible)
- [x] `M0-WP4`: SHA-pinned Rust/cargo-deny/pnpm/WebKitGTK setup synced across both `.github/workflows/ci.yaml` and `.forgejo/workflows/ci.yaml`
- [x] Full `tauri build --debug --no-bundle`, `verify.ps1 -GitleaksExternal` (`0 failures`), and Layer-2 security/license re-audit (`PASS`, `0` Blockers)
- [ ] User tests live editing in `pnpm --dir frontend run tauri dev`, runs GPG-signed commit, merges to `main`, pushes for green GitHub CI
- [ ] Next: Milestone **M2** (project tree + explicit root scope warning, PDF/PNG/SVG export, offline `@local`/`@preview` cache, OFL fallback fonts + font scan caps, About dialog non-affiliation notice, subprocess compile isolation evaluation)

## Open Questions & Blockers

- Local optional tools still absent: `gitleaks`, `shellcheck`, `PyYAML`, `pre-commit` (enforced in GitHub Actions CI).
- Temporary `deny.toml` ignores for upstream `quick-xml 0.38.4` (`RUSTSEC-2026-0194`, `RUSTSEC-2026-0195` via `typst 0.15.1` -> `citationberg 0.7.0`); remove on upstream upgrade.
- M2/M3 follow-ups from L2 re-audit: OS-level compile subprocess isolation (plus `\0asm` magic-header check), `spawn_blocking` around `write_file_atomic`, older WebKit `ShadowRoot.adoptedStyleSheets` note.

## Last Verification

- **L1:** `verify.ps1 -GitleaksExternal` (`VERIFICATION PASSED (0 failures)`), `cargo clippy` 0 warnings, Rust `3/3` unit + `10/10` integration tests, frontend `3/3` tests, `cargo deny` OK, `check:licenses` `38/38` OK, `tauri build --debug --no-bundle` exit `0`.
- **L2:** Re-audit `PASS` (`0` Blockers; `[W-01]` watchdog race fixed with `Mutex<WatchdogState>` + `[N-01]` ADR-0004 wording synced).

## Next Concrete Step

User tests live editing in `.worktrees/m1-split-view-mvp` (`pnpm --dir frontend run tauri dev`), GPG-signs commit on `feat/m1-split-view-mvp`, merges to `main`, and pushes to trigger full GitHub CI.

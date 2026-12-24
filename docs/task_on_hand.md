# Active Task (`docs/task_on_hand.md`)

> Prune completed noise at every handoff. Keep only active state, open blockers, remaining steps, and next action.

- **Task:** Milestone M0 (`M0-WP1` + `M0-WP2` + `M0-WP3`) — Runnable Satzwerk Tauri v2 Shell
- **Status:** `Implemented in Worktree — Ready for User Test & L3 Merge`
- **Branch / Worktree:** `chore/m0-foundation` (`.worktrees/m0-foundation`)
- **Refs:** `docs/roadmap.md`, `docs/specs.md` (`SEC-002`–`005`, `FR-002`), `docs/adr/0001`–`0004`, `THIRD_PARTY_NOTICES.md`

## Open Checkboxes

- [x] Upgraded local Rust to `1.101.0` (`rustfmt`, `clippy`) and installed `cargo-deny 0.22.3`
- [x] `M0-WP1`: Rust workspace (`Cargo.toml`, `Cargo.lock`, `deny.toml`, `crates/typst-editor-core` pure core + `normalize_relative_path` seed, `THIRD_PARTY_NOTICES.md`)
- [x] `M0-WP2`: Vanilla TS + Vite frontend (`23` packages, `ignore-scripts=true`, Biome, `node --test`, `check-licenses.mjs`, safe DOM rendering without `innerHTML`, `3.42 kB` JS bundle)
- [x] `M0-WP3`: Minimal secure Tauri v2 shell (`src-tauri/`, strict `csp` + `devCsp`, `core:default`-only capability, original placeholder icons, native Windows `satzwerk.exe` built)
- [ ] User tests `pnpm --dir .worktrees/m0-foundation/frontend run tauri dev` on Windows 11 and approves merge into `main`
- [ ] `M0-WP4`: Activate SHA-pinned Rust/cargo-deny/pnpm toolchain jobs in `.github/workflows/ci.yaml` & `.forgejo/workflows/ci.yaml` (`W-06`)
- [ ] Next: Milestone **M1** (`M1-WP1` canonicalized VFS jail & overlay → `M1-WP6` split-view live Typst preview)

## Open Questions & Blockers

- Local optional tools still absent: `gitleaks`, `shellcheck`, `PyYAML`, `pre-commit` (covered in GitHub Actions CI).

## Last Verification

- **L1:** Pending re-run after fixing L2 warnings `W-01`–`W-04` (`normalize_relative_path` Windows edge cases, `check-licenses.mjs` paren/AND/dedup).
- **L2:** Passed (independent read-only audit verdict **`PASS`**, **`0` Blockers**; `W-01`–`W-04` fixed, `W-05` tracked for multi-OS CI in `M0-WP4`).

## Next Concrete Step

Verify `verify.ps1 -GitleaksExternal` and L2 audit in `.worktrees/m0-foundation`, commit atomically on `chore/m0-foundation`, let user launch `satzwerk.exe` / `tauri dev` on Windows 11, then merge to `main` after approval.

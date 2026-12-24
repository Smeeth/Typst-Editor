# Active Task (`docs/task_on_hand.md`)

> Prune completed noise at every handoff. Keep only active state, open blockers, remaining steps, and next action.

- **Task:** Pre-M0 Foundation Published (**Satzwerk** — ready for Milestone M0)
- **Status:** `Published on GitHub — CI Fix & README Polish`
- **Branch / Worktree:** `main` (`https://github.com/Smeeth/Typst-Editor`; start M0 in `.worktrees/<wp>`)
- **Refs:** `docs/context.md`, `docs/specs.md`, `docs/architecture.md`, `docs/threat_model.md`, `docs/roadmap.md`, `docs/adr/0001`–`0004`

## Open Checkboxes

- [x] Decisions #1–#7 locked (`Satzwerk`, Codeberg primary + GitHub mirror, Vanilla TS + Vite + CodeMirror 6, strict offline-only `@preview` default, small OFL fallback font set, GitHub/Codeberg PVR)
- [x] ADRs `0001`–`0004` and core specs (`SEC-004`, `SEC-005`, `FR-002`–`005`, `NFR-004`–`005`) promoted to `Accepted`
- [x] L2 warnings `W-01`–`W-05` resolved in `scripts/verify.*` & `tests/test_scripts.*` (plus cargo PATH auto-discovery)
- [x] Fixed Linux CI exec bits (`100755`) on `scripts/*.sh`, `scripts/*.py`, and `tests/test_scripts.sh` + polished public `README.md`, `SECURITY.md`, and PR template
- [ ] Enable **Private Vulnerability Reporting** in GitHub Settings → Code security (and attach Codeberg mirror when ready)
- [ ] Install remaining local prereqs: `cargo-deny`, `gitleaks` (optional: `PyYAML`, `shellcheck`, `pre-commit`)
- [ ] Start **M0-WP1** (`.worktrees/m0-rust-workspace`) and **M0-WP2** (`.worktrees/m0-frontend-skeleton`) in parallel
- [ ] In `M0-WP4`: pin Forgejo runner container with `python3-yaml` + `shellcheck` so Forgejo enforces `--strict` (`W-06`)

## Open Questions & Blockers

- **Local toolchain gap:** `rustc 1.91.1`, `cargo 1.91.1` (`rustfmt`, `clippy`), `node v25.4.0`, `pnpm 10.22.0`, `Python 3.15.2`, `git 2.56.1.windows.2`, and `pwsh 7+` are installed; `cargo-deny` and `gitleaks` (plus optional `PyYAML`/`shellcheck`/`pre-commit`) are still missing locally.

## Last Verification

- **L1:** Passed (`verify.ps1 -GitleaksExternal` exit `0`, `always_on=3,920 B`, `metadata=2,938 B`, `AGENTS.md=27 L`, `LICENSE` SHA-256 verified, embedded Python byte-identical; `tests/test_scripts.ps1` `51/51` passed).
- **L2:** Passed (fresh-context read-only re-audit verdict **`PASS`**, **`0` Blockers**; override-config `csp: null` and cross-OS `$env:USERPROFILE` guards patched).

## Next Concrete Step

Commit the accepted Satzwerk Pre-M0 baseline on `main`, install `cargo-deny` + `gitleaks`, then kick off `M0-WP1` (`.worktrees/m0-rust-workspace`) and `M0-WP2` (`.worktrees/m0-frontend-skeleton`) in parallel.

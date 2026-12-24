# Development Log (`docs/development_log.md`)

> **STRICT APPEND-ONLY RULE:**
> Never rewrite, shorten, reorder, or delete existing entries.
> Corrections or reversals must be appended as a new dated entry at EOF (`<= 3` lines per entry).

## Entry Format

```markdown
- **YYYY-MM-DD — `<title>`:** <what changed & why>.
  **Verify:** <L1/L2 commands & verdict>. **Refs:** <paths/ADR/PRP>.
```

---

## Project Initialization

- **2026-12-24 — Pre-M0 template adaptation & full project conception:** Adapted `D:\Quelltext\coding-template` to a Tauri v2 Typst Editor (`GPL-3.0-or-later`), normalized canonical FSF `LICENSE` SHA-256, fixed WindowsApps `python3.exe` stub + Python `< 3.10` annotations, extended `scripts/verify.*` & `tests/` with `//` SPDX + Tauri CSP/capability guards, and authored `docs/context.md`, `specs.md`, `architecture.md`, `threat_model.md`, `roadmap.md`, and ADRs `0001`–`0004` (zero production code).
  **Verify:** L1 `verify.ps1 -GitleaksExternal` exit `0` (`always_on=3,920 B`, `metadata=2,938 B`, `AGENTS.md=27 L`) & `test_scripts.ps1` `44/44`; L2 `PASS` (`0` Blockers; `W-03` fixed, `W-01`/`W-02`/`W-04`–`W-06` tracked for M0). **Refs:** `AGENTS.md`, `docs/architecture.md`, `docs/threat_model.md`, `docs/roadmap.md`, `docs/adr/0001`–`0004`.
- **2026-12-24 — Accepted Pre-M0 baseline (Satzwerk) & L2 warning hardening:** Locked all 7 decisions, promoted ADRs `0001`–`0004` and specs to `Accepted`, hardened `scripts/verify.*` & `tests/` (`W-01`–`W-05`, override `csp: null`, cross-OS `.cargo/bin` PATH), and committed baseline.
  **Verify:** L1 `verify.ps1 -GitleaksExternal` exit `0` & `test_scripts.ps1` `51/51`; L2 re-audit `PASS` (`0` Blockers). **Refs:** `docs/adr/0001`–`0004`, `docs/specs.md`, `scripts/verify.*`, `tests/test_scripts.*`.
- **2026-12-24 — CI exec-bit fix & public README launch polish:** Diagnosed GitHub Actions run `51671986097` failure (`100644` mode bits on POSIX/Python scripts during `tests/test_scripts.sh`), fixed via `git update-index --chmod=+x` + `chmod +x` in fixture, polished `README.md` with badges/Mermaid/roadmap, finalized `SECURITY.md` advisory link, and added `.github/PULL_REQUEST_TEMPLATE.md`.
  **Verify:** Pending push + live GitHub Actions re-run confirmation. **Refs:** `tests/test_scripts.sh`, `README.md`, `SECURITY.md`, `.github/PULL_REQUEST_TEMPLATE.md`.
- **2026-12-24 — Milestone M0 (`M0-WP1`–`WP3`) runnable Tauri v2 shell:** Scaffolded pure `crates/typst-editor-core`, `deny.toml`, Vanilla TS + Vite frontend (`23` deps, `check-licenses.mjs`, `3.42 kB` JS), and secure `src-tauri/` shell (`core:default` only, strict CSP, original icons) in `.worktrees/m0-foundation` after upgrading Rust to `1.101.0` and installing `cargo-deny 0.22.3`.
  **Verify:** L1 `verify.ps1 -GitleaksExternal` exit `0` (`cargo fmt`/`clippy`/`test`/`deny`, frontend `typecheck`/`lint`/`test`/`check:licenses`, Tauri CSP/caps/SPDX); L2 `PASS` (`0` Blockers; `W-01`–`W-04` fixed, `W-05` tracked for `M0-WP4`). **Refs:** `Cargo.toml`, `deny.toml`, `crates/typst-editor-core/`, `frontend/`, `src-tauri/`.
- **2026-12-24 — Milestone M1 (`M1-WP1`–`WP6`) & `M0-WP4` CI:** Implemented hardened offline `typst 0.15.1` core (canonicalized VFS single-handle reads, pixel/tile/timeout/WASM caps, mutex watchdog + `catch_unwind`), Tauri v2 `spawn_blocking` dialogs/atomic save/binary PNG IPC (`img-src 'self' blob:`), CodeMirror 6 `ShadowRoot` split-view (`38` npm deps), and SHA-pinned GitHub + Forgejo CI in `.worktrees/m1-split-view-mvp`.
  **Verify:** L1 `verify.ps1 -GitleaksExternal` exit `0` (`0 failures`, Rust `3/3`+`10/10`, frontend `3/3`, `cargo deny` OK, `check:licenses` `38/38`) & `tauri build --debug --no-bundle` OK; L2 re-audit `PASS` (`0` Blockers; watchdog race fixed with `Mutex<WatchdogState>`). **Refs:** `crates/typst-editor-core/`, `src-tauri/`, `frontend/`, `.github/workflows/ci.yaml`, `.forgejo/workflows/ci.yaml`, `docs/adr/0003`–`0004`.

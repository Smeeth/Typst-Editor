# MVP Roadmap & Isolated Work Packages (`docs/roadmap.md`)

> **Status:** Accepted Pre-M0 Roadmap (ready for `M0-WP1` & `M0-WP2` in isolated worktrees).
> **Rule:** Every work package (`M0-WP*`, `M1-WP*`) runs in an isolated Git worktree (`.worktrees/<slug>`) with clean non-overlapping file boundaries, L1 `scripts/verify.*`, and L2 `auditor` review (Tier 1/2). All unverified crate/npm/action versions are marked `[PIN_REQUIRED]`.

## 1. Milestone Overview

| Milestone | Goal | Exit Gate |
| :--- | :--- | :--- |
| **M0 — Foundation** | Cargo/pnpm workspace skeletons, `deny.toml`, strict Tauri v2 shell/CSP/capabilities, JS license audit, CI toolchain activation | Clean CI across GitHub (+ Codeberg if active), `cargo deny check` & `check:licenses` green, blank secure Tauri window opens |
| **M1 — Split-View MVP** | Decoupled `typst-editor-core` (overlay, VFS jail, async compile/render worker, diagnostics) + CodeMirror 6 split-view + `typst-preview://` live PNG preview | Open/edit/save `.typ`, live non-blocking preview, click-to-jump errors, traversal tests passing |
| **M2 — Daily-Driver Editor** | Scoped project file tree, system/project font management, offline `@local`/`@preview` package store & safe archive import, PDF/PNG/SVG export, local settings | Full offline authoring workflow across Windows, macOS, Linux |
| **M3 — Intelligence & Packaging** | Span-based bidirectional code-preview sync, optional opt-in Tinymist LSP (Desktop), reproducible desktop installers/matrix, Apache-2.0 `NOTICE` bundling | Signed/reproducible builds (exact distribution scope per Maintainer), L2 security audit PASS |

---

## 2. M0 — Repository, Toolchain, CI & License-Gate Foundation

*Prerequisite:* Local Rust `1.91.1` (`cargo 1.91.1`, `rustfmt`, `clippy`) + `node v25.4.0` + `pnpm 10.22.0` verified. Remaining local prereqs: install `cargo-deny` and `gitleaks` (optional: `PyYAML`, `shellcheck`, `pre-commit`). Exact crate/npm/action pins (`[PIN_REQUIRED]`) are resolved and frozen in lockfiles during each M0 WP.

### `M0-WP1` — Rust Workspace & `typst-editor-core` Skeleton

- **Branch / Worktree:** `chore/m0-rust-workspace` (`.worktrees/m0-rust-workspace`)
- **Risk Tier:** Tier 2 (new dependencies, architecture boundary, license policy)
- **Dependencies:** Maintainer sign-off
- **Owned Files:** `Cargo.toml`, `Cargo.lock`, `deny.toml`, `crates/typst-editor-core/Cargo.toml`, `crates/typst-editor-core/src/lib.rs`, `THIRD_PARTY_NOTICES.md` (or `NOTICE` seed)
- **Pins Needed:** Rust MSRV/toolchain `[PIN_REQUIRED]`, `typst` crate family `[PIN_REQUIRED]` (decide minimal deps for M0 skeleton)
- **Acceptance Criteria:**
  - `cargo fmt --all -- --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo test --workspace` exit `0`.
  - `deny.toml` enforces exact GPLv3+ license allowlist (rejects `GPL-2.0-only`, SSPL, Source-Available, Non-Commercial) and `cargo deny check` exits `0`.
  - `crates/typst-editor-core` has zero `tauri`/DOM dependencies and passes 3-line `//` SPDX check.

### `M0-WP2` — Frontend Skeleton & JS License Gate

- **Branch / Worktree:** `chore/m0-frontend-skeleton` (`.worktrees/m0-frontend-skeleton`)
- **Risk Tier:** Tier 2 (new npm dependencies, supply chain)
- **Dependencies:** `ADR-0002` accepted (Vanilla TypeScript + Vite)
- **Owned Files:** `frontend/package.json`, `frontend/pnpm-lock.yaml`, `frontend/.npmrc` (`ignore-scripts=true`), `frontend/tsconfig.json`, `frontend/vite.config.ts`, `frontend/index.html`, `frontend/src/main.ts`, `frontend/scripts/check-licenses.*` (or license-checker config)
- **Pins Needed:** `vite` `[PIN_REQUIRED]`, `typescript` `[PIN_REQUIRED]`, linter/formatter `[PIN_REQUIRED]`, license-check tool `[PIN_REQUIRED]` (verify GPLv3+-compatible license of tool itself!)
- **Acceptance Criteria:**
  - `pnpm --dir frontend install --frozen-lockfile --ignore-scripts` succeeds cleanly.
  - `pnpm --dir frontend run typecheck`, `lint`, `test`, `check:licenses`, and `build` exit `0`.
  - Zero external CDN/font URLs in `frontend/index.html`.
  - All files under `frontend/src/` pass 3-line `//` SPDX check.

### `M0-WP3` — Minimal Tauri v2 Shell, Strict CSP & Capabilities

- **Branch / Worktree:** `chore/m0-tauri-shell` (`.worktrees/m0-tauri-shell`)
- **Risk Tier:** Tier 2 (Tauri security boundary, CSP, capabilities)
- **Dependencies:** `M0-WP1`, `M0-WP2`
- **Owned Files:** `src-tauri/Cargo.toml`, `src-tauri/build.rs`, `src-tauri/tauri.conf.json`, `src-tauri/capabilities/default.json`, `src-tauri/src/main.rs`, `src-tauri/src/state.rs`, `src-tauri/icons/` (original placeholder icons, **no** Typst logo)
- **Pins Needed:** `tauri` v2 `[PIN_REQUIRED]`, `@tauri-apps/cli` / `@tauri-apps/api` `[PIN_REQUIRED]`
- **Acceptance Criteria:**
  - `src-tauri/tauri.conf.json` sets strict non-null `app.security.csp` (no `unsafe-eval`, no external origins).
  - `src-tauri/capabilities/default.json` grants minimal scoped permissions only (zero `fs:allow-all`, `shell:allow-open`, `http:allow-all`).
  - `scripts/verify.*` Tauri CSP/capability guard passes; empty app window builds and launches offline.
  - Icons comply with Typst Brand Guidelines.

### `M0-WP4` — Activate Dual-Forge CI Toolchain & Pinning

- **Branch / Worktree:** `chore/m0-ci-toolchain` (`.worktrees/m0-ci-toolchain`)
- **Risk Tier:** Tier 2 (CI/supply chain)
- **Dependencies:** `M0-WP1`, `M0-WP2`, `M0-WP3`
- **Owned Files:** `.github/workflows/ci.yaml`, `.forgejo/workflows/ci.yaml` (if Codeberg active), `renovate.json`
- **Pins Needed:** Rust setup action SHA `[PIN_REQUIRED]`, `cargo-deny` action/binary pin `[PIN_REQUIRED]`, pnpm/Node setup action SHA `[PIN_REQUIRED]`, Linux WebKitGTK system package versions `[PIN_REQUIRED]`
- **Acceptance Criteria:**
  - Both CI workflows pass `scripts/verify.sh --strict --gitleaks-external` and run Rust + Frontend + Tauri gates on push/PR.
  - Zero `:latest`, zero floating `@main`, `permissions: contents: read` intact.

---

## 3. M1 — Minimal Split-View MVP (Async Live Preview & Diagnostics)

*Exit Goal:* Edit a local `.typ` file side by side with a non-blocking live PNG preview and clickable compiler error/warning diagnostics.

### `M1-WP1` — Canonicalized VFS Jail, Limits & In-Memory Overlay (`core`)

- **Branch / Worktree:** `feat/m1-core-vfs-overlay` (`.worktrees/m1-core-vfs-overlay`)
- **Risk Tier:** Tier 2 (`SEC-004` security boundary)
- **Dependencies:** `M0-WP1`
- **Owned Files:** `crates/typst-editor-core/src/vfs.rs`, `overlay.rs`, `limits.rs`, `diagnostics.rs` (+ unit/integration tests under `crates/typst-editor-core/tests/vfs_security.rs`)
- **Acceptance Criteria:**
  - Canonicalized project-root resolver rejects `..`, absolute paths, drive/UNC/device paths, NUL bytes, and symlink escapes pointing outside root.
  - Overlay serves unsaved RAM buffers without touching disk; immutable snapshot keys support `generation_id`.
  - Automated negative security test suite passes on Windows & Linux.

### `M1-WP2` — Typst `World`, Incremental Cache & Basic Font Loader (`core`)

- **Branch / Worktree:** `feat/m1-core-world-fonts` (`.worktrees/m1-core-world-fonts`)
- **Risk Tier:** Tier 1/2 (new parser/font bounds)
- **Dependencies:** `M1-WP1`
- **Owned Files:** `crates/typst-editor-core/src/world.rs`, `fonts.rs`, `lib.rs` (+ tests)
- **Pins Needed:** `typst` `[PIN_REQUIRED]`, font-scan crate (`fontdb` or equivalent GPLv3+-compatible) `[PIN_REQUIRED]`
- **Acceptance Criteria:**
  - Compiles a multi-page `.typ` document with relative `#import`/`#image` exclusively through `vfs.rs`.
  - Enforces font file-size cap and gracefully skips corrupt fonts with a warning diagnostic.
  - `comemo` cache reuses unchanged modules across consecutive edits.

### `M1-WP3` — Async Compile/Render Worker & PNG Tile Renderer (`core`)

- **Branch / Worktree:** `feat/m1-core-worker-render` (`.worktrees/m1-core-worker-render`)
- **Risk Tier:** Tier 1 (concurrency & DoS bounds)
- **Dependencies:** `M1-WP2`
- **Owned Files:** `crates/typst-editor-core/src/worker.rs`, `render.rs` (+ tests)
- **Pins Needed:** `typst-render` `[PIN_REQUIRED]`
- **Acceptance Criteria:**
  - Dedicated background thread executes compile/render jobs with debounce, `generation_id` cancellation, and timeout/page-limit guards.
  - Outputs page dimensions metadata + viewport-requested HiDPI PNG bytes (`Vec<u8>`).
  - Stress test confirms newer edit supersedes slow in-flight compile without deadlocks.

### `M1-WP4` — Tauri IPC Commands & `typst-preview://` Protocol (`src-tauri`)

- **Branch / Worktree:** `feat/m1-tauri-ipc-protocol` (`.worktrees/m1-tauri-ipc-protocol`)
- **Risk Tier:** Tier 2 (`SEC-005` IPC/protocol boundary)
- **Dependencies:** `M0-WP3`, `M1-WP3`
- **Owned Files:** `src-tauri/src/commands.rs`, `src-tauri/src/protocol.rs`, `src-tauri/src/state.rs`, `src-tauri/src/main.rs`, `src-tauri/capabilities/default.json`, `src-tauri/tauri.conf.json`
- **Pins Needed:** Tauri dialog plugin v2 `[PIN_REQUIRED]` (scoped strictly to user-initiated Open/Save)
- **Acceptance Criteria:**
  - Typed commands: `open_file_dialog`, `save_file`, `new_document`, `update_buffer`, `get_preview_meta`, `get_diagnostics`.
  - `typst-preview://tile/<gen>/<page>/<dpi>` parses strictly numeric params, serves PNG bytes from worker cache only (never filesystem paths), and returns `404` on stale/invalid requests.
  - CSP updated solely to allow `img-src 'self' typst-preview: blob: data:`.

### `M1-WP5` — CodeMirror 6 Editor, Typst Highlighting & Diagnostics UI (`frontend`)

- **Branch / Worktree:** `feat/m1-ui-editor` (`.worktrees/m1-ui-editor`)
- **Risk Tier:** Tier 1
- **Dependencies:** `M0-WP2`, `M1-WP4`
- **Owned Files:** `frontend/src/ipc.ts`, `frontend/src/editor/**`
- **Pins Needed:** `@codemirror/*` packages `[PIN_REQUIRED]` (MIT)
- **Acceptance Criteria:**
  - Edits sync via debounced `update_buffer` IPC with zero typing lag.
  - Syntax highlighting works offline; compiler errors/warnings appear inline and in a keyboard-navigable panel (click jumps to line/col; all strings safely escaped via `textContent`).

### `M1-WP6` — Split-View Shell & Virtualized Live PNG Preview (`frontend`)

- **Branch / Worktree:** `feat/m1-ui-preview` (`.worktrees/m1-ui-preview`)
- **Risk Tier:** Tier 1
- **Dependencies:** `M1-WP4`, `M1-WP5`
- **Owned Files:** `frontend/src/preview/**`, `frontend/src/main.ts`, `frontend/src/styles/**`
- **Acceptance Criteria:**
  - Resizable split-view renders visible pages via `typst-preview://` PNG `<img>` / `<canvas>` elements with HiDPI scaling and zoom controls.
  - Zero inline SVG DOM injection, zero external requests; end-to-end offline smoke test passes (new/open/edit/compile error/fix/save).

---

## 4. M2 & M3 — High-Level Scope (Decomposed When M1 Closes)

### M2 — Daily-Driver Editor
- **Workspace:** Scoped project file tree (create/rename/open inside canonicalized project root), unsaved-changes indicators, recent files list.
- **Fonts & Offline Packages:** Project font folder selector, small bundled **OFL fallback font set** (attributed in `THIRD_PARTY_NOTICES.md`), font browser/diagnostics, strict offline-only `@local` + pre-cached `@preview` browser, safe offline `.tar.gz` package importer.
- **Export:** PDF (`typst-pdf`), PNG (`typst-render`), SVG (`typst-svg`) export via native OS Save dialog with atomic temp-write + rename.
- **Settings:** Local-only JSON/TOML settings in OS app config dir (theme light/dark/system, editor font/size, tab size, debounce, zoom defaults, keyboard shortcut map).

### M3 — Language Intelligence, Sync & Reproducible Packaging
- **Bidirectional Sync:** `typst::syntax::Span` ↔ frame hit-testing (`Jump::Source` / `Jump::Position`) with subtle highlight overlay.
- **Optional Tinymist LSP (Desktop Only):** Opt-in stdio bridge in `src-tauri/src/lsp_bridge.rs` scoped to project root, binary checksum verification if bundled, graceful fallback to `typst-editor-core` native outline/diagnostics.
- **Packaging & Release:** Reproducible Desktop build matrix (Windows MSI/NSIS, macOS DMG, Linux AppImage/DEB — exact formats & signing decided in M2), bundled `LICENSE` + `THIRD_PARTY_NOTICES.md` (Apache-2.0 `NOTICE`s), SBOM generation, Linux WebKitGTK Wayland/DMA-BUF troubleshooting guide.

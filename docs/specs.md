# Specifications (`docs/specs.md`)

> Single Source of Truth for `SEC-*`, `FR-*`, and `NFR-*` requirements. Layer-2 audits verify all diffs against this file.
> Status values: `Draft` | `Proposed` | `Accepted` | `Implemented` | `Deprecated`.

## 1. Security, Licensing & Brand (`SEC`) — Priority 1

### SEC-001: Zero-Secret Repository Hygiene

- **Status:** `Accepted`
- **Acceptance Criteria:**
  - `.gitignore` and `.aiignore` exclude `.env`, `.env.*` (except `.env.example`), and key/cert files across root and subdirectories.
  - `.gitleaks.toml` allowlists only `.env.example`, `.gitleaks.toml`, documented placeholder regexes, and `GPL-3.0-or-later`.
  - CI workflows and `scripts/verify.*` reject tracked secret files and scan for leaked credentials.

### SEC-002: Least-Privilege CI, Input Validation, Hooks & Deterministic Pinning

- **Status:** `Accepted`
- **Acceptance Criteria:**
  - Both CI workflows set `permissions: contents: read`, pin actions by 40-char commit SHA, and pin OCI images by `@sha256` digest; `.pre-commit-config.yaml` pins hooks by 40-char SHA; `renovate.json` manages updates.
  - `Cargo.lock` and `pnpm-lock.yaml` are committed and consumed with `--locked` / `--frozen-lockfile` (`ignore-scripts=true` for pnpm/npm).
  - `scripts/worktree.*` reject path traversal (`..`, `/`, `\`), invalid task names, leading `-`, and invalid Git refs.
  - `.agents/hooks.json` + `scripts/agent-guard.py` deterministically deny destructive commands, mutating `gh` commands, and `.env`/key file access, and prompt (`force_ask`) on direct `main`/`master` commits.

### SEC-003: `GPL-3.0-or-later` License Gate, Supply Chain & Typst Brand Guidelines

- **Status:** `Accepted`
- **Acceptance Criteria:**
  - Root `LICENSE` matches canonical FSF GPLv3 SHA-256 (`3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`), verified by `scripts/verify.*`.
  - Automated `cargo-deny` (`deny.toml`, once added in M0) and JS lockfile license check allow only GPLv3+-compatible licenses (`MIT`, `Apache-2.0`, `BSD-2-Clause`, `BSD-3-Clause`, `ISC`, `Zlib`, `Unicode-3.0`, `MPL-2.0`, `GPL-3.0-or-later`) and fail on `GPL-2.0-only`, SSPL, Source-Available, Non-Commercial, proprietary, or unlicensed dependencies.
  - Apache-2.0 `NOTICE` attributions are preserved in repository/release packaging.
  - Source/script files carry the 3-line SPDX header (`#` for `scripts/` and `tests/`, `//` for `crates/`, `src-tauri/src/`, `frontend/src/`).
  - Project name, iconography, and docs comply with Typst Brand Guidelines and state non-affiliation with Typst GmbH.

### SEC-004: Untrusted `.typ` Document Sandbox & Project-Root Path Isolation

- **Status:** `Accepted` *(activates in M1)*
- **Acceptance Criteria:**
  - All filesystem reads initiated by Typst (`#import`, `#include`, `#image`, `#read`, `#csv`, `#json`, `#bibliography`) pass through a single canonicalized `typst-editor-core` VFS gateway confined strictly to the opened project root (and explicitly allowed read-only font/package cache dirs).
  - Path traversal (`..`), absolute paths outside root, NUL bytes, Windows UNC/device paths, and symlink escapes resolving outside allowed roots fail closed with structured errors.
  - Package archive extraction (`@preview`/`@local`, when imported manually offline) rejects zip-slip/tar-slip paths, symlinks, excessive entry counts, and decompression bombs.
  - `@preview` resolution is strictly **offline-only** in M1/M2 (local cache + validated manual `.tar.gz` import; zero automatic downloads).
  - Compile/render jobs enforce configurable memory/time/recursion/page limits (and disable arbitrary untrusted network fetches).

### SEC-005: Tauri v2 Least-Privilege Capabilities, Strict CSP & Zero-Telemetry

- **Status:** `Accepted` *(activates in M0/M1)*
- **Acceptance Criteria:**
  - `src-tauri/tauri.conf.json` defines an explicit, non-null `app.security.csp` with no `unsafe-eval`, no external HTTP(S)/WS origins, and `default-src 'self'`.
  - `src-tauri/capabilities/*.json` grant only strictly scoped per-window permissions; wildcard `fs:allow-all`, unrestricted `shell:allow-open`, and `http:allow-all` are forbidden (verified by `scripts/verify.*`).
  - Live preview renders via rasterized PNG bytes returned over binary Tauri IPC (`tauri::ipc::Response` → WebView `Blob` URLs with `URL.revokeObjectURL` cleanup; `img-src 'self' blob:`) rather than injecting untrusted SVG markup into the WebView DOM.
  - Zero telemetry, analytics, auto-update beacons, or outbound network calls in default configuration; any future opt-in `@preview` download requires a dedicated ADR and explicit per-action user consent.

## 2. Functional Requirements (`FR`)

### FR-001: Dual-OS Scripts, Self-Tests & Dual-Forge CI

- **Status:** `Accepted`
- **Acceptance Criteria:**
  - Feature parity across WSL2 Ubuntu (`scripts/verify.sh`, `scripts/worktree.sh`) and Windows PowerShell 7+ (`scripts/verify.ps1`, `scripts/worktree.ps1`), incl. `.gitignore`-aware discovery, `//` + `#` SPDX checks, Tauri CSP/capability checks, and pre-M0-safe Rust/Frontend hooks.
  - `tests/test_scripts.sh` and `tests/test_scripts.ps1` verify all script, SPDX, Tauri-guard, and `agent-guard.py` invariants.
  - `.github/workflows/ci.yaml` and `.forgejo/workflows/ci.yaml` delegate verification to `./scripts/verify.sh` and `./tests/test_scripts.sh`.

### FR-002: Decoupled `typst-editor-core` Crate & World/VFS Contract

- **Status:** `Accepted` *(M0/M1)*
- **Acceptance Criteria:**
  - `crates/typst-editor-core` compiles and passes `cargo test` with zero dependency on `tauri`, WebView APIs, or browser DOM APIs.
  - Exposes typed Rust interfaces for document sessions, in-memory buffer overlays, canonicalized VFS resolution, incremental compilation, page tile rendering, diagnostics, export, and span mapping.

### FR-003: Split-View MVP with Async Live Preview & Diagnostics (M1)

- **Status:** `Accepted` *(M1)*
- **Acceptance Criteria:**
  - Users can create/open/save a local `.typ` file (native OS dialogs), edit in CodeMirror 6 with syntax highlighting, and view live multi-page preview side by side.
  - Compilation and rendering run asynchronously on a dedicated worker with debounce and cancellation of superseded jobs (UI stays responsive during heavy compiles).
  - Compiler errors and warnings display with file, line/column span, message, and click-to-jump navigation.

### FR-004: Daily-Driver Workspace, Fonts, Offline Packages & Export (M2)

- **Status:** `Accepted` *(M2)*
- **Acceptance Criteria:**
  - Scoped project folder tree (canonicalized root), configurable font directories (system + project + bundled fallback), and offline `@local` / pre-cached `@preview` package management.
  - Export to PDF, PNG, and SVG via native Save dialog with structured error feedback.
  - Minimal local-only user settings (font size, theme, tab size, debounce, zoom) stored in OS app config dir.

### FR-005: Span-Based Bidirectional Sync & Optional Tinymist LSP (M3)

- **Status:** `Accepted` *(M3)*
- **Acceptance Criteria:**
  - Click-in-preview jumps to source `Span`; cursor/jump command highlights and scrolls the corresponding preview location.
  - Optional Desktop integration of Tinymist LSP (opt-in/toggleable, scoped strictly to project root, clean fallback to native `typst-editor-core` intel when unavailable or disabled).

## 3. Non-Functional Requirements (`NFR`)

### NFR-001: Hard-Enforced Agent Token Efficiency

- **Status:** `Accepted`
- **Acceptance Criteria:**
  - `AGENTS.md`: no YAML frontmatter, `<= 70` lines, `@path` pointers only.
  - Combined `AGENTS.md` + `always_on` rules `<= 6,000` bytes (target `<= 4,500` bytes).
  - Combined YAML frontmatter metadata across conditional rules, skills, and agents `<= 4,500` bytes.
  - Every `.agents/skills/*/SKILL.md` `<= 100` lines; `docs/task_on_hand.md` stays pruned; `docs/development_log.md` stays append-only with `<= 3` lines/entry.
  - Enforced automatically by `scripts/verify.*`.

### NFR-002: Cross-OS Git Hygiene

- **Status:** `Accepted`
- **Acceptance Criteria:**
  - `.gitattributes` and `.editorconfig` enforce UTF-8, LF default (incl. `*.rs`, `*.ts`, `*.sh`, `*.py`, `*.typ`), CRLF for `*.ps1`, and binary markers for desktop/Tauri/Typst assets.

### NFR-003: Risk-Tiered Workflow & Antigravity Orchestration

- **Status:** `Accepted`
- **Acceptance Criteria:**
  - `AGENTS.md`, `.agents/rules/`, and `audit-and-verify` enforce `Tier 0` (L1), `Tier 1` (worktree + L1 + L2), and `Tier 2` (full loop + `antigravity-orchestration`).

### NFR-004: Latency, Non-Blocking UI & Memory Ceilings

- **Status:** `Accepted` *(M1/M2)*
- **Acceptance Criteria:**
  - Keystroke-to-UI response remains smooth (`< 16 ms` budget on editor thread) regardless of Typst compile duration.
  - Incremental warm recompiles run off the UI thread with superseded-job cancellation and viewport-prioritized tile rendering.
  - Bounded font, tile, package, and `comemo` caches prevent unbounded RSS growth (exact numeric targets benchmarked in M1 via `performance-investigation` playbook).

### NFR-005: Cross-Platform Desktop Parity & Future Portability

- **Status:** `Accepted` *(M0–M3)*
- **Acceptance Criteria:**
  - Desktop builds target Windows (WebView2), macOS (WKWebView), and Linux (WebKitGTK) from one shared `typst-editor-core` + `src-tauri` + `frontend` codebase.
  - Core API design avoids Desktop-only OS assumptions (`std::process::Command`, raw filesystem assumptions) so future Tauri v2 Mobile or `wasm32`/PWA frontends can swap in platform adapters cleanly.

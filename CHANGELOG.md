# Changelog

Notable changes follow [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Adapted repository foundation from `D:\Quelltext\coding-template` for an offline-first Cross-Platform Typst Editor on Tauri v2 (`GPL-3.0-or-later`).
- Added `.aiignore`, Rust/Node/Tauri/Typst `.gitignore`, `.editorconfig`, `.gitattributes`, and `.vscode/` extensions/settings.
- Added complete Pre-M0 project conception: `docs/context.md`, `docs/specs.md`, `docs/architecture.md`, `docs/threat_model.md`, `docs/roadmap.md`, and `docs/adr/0001`–`0004`.
- Extended `scripts/verify.sh` and `scripts/verify.ps1` with `//`-style 3-line SPDX checks and pre-M0-safe hooks for Cargo, pnpm, and Tauri capability/CSP checks.
- Updated `tests/test_scripts.sh` and `tests/test_scripts.ps1` to test `//`-style SPDX header enforcement and remove template-only guide parity checks.
- Normalized root `LICENSE` to canonical LF FSF GNU GPLv3 text (`SHA-256: 3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`).
- Locked Pre-M0 decisions (**Satzwerk**, Codeberg primary + GitHub mirror, Vanilla TypeScript + Vite + CodeMirror 6, strict offline-only `@preview` default, M2 OFL fallback fonts, GitHub/Codeberg PVR) and promoted ADRs `0001`–`0004` and specs to `Accepted`.
- Added `Cargo.toml`, `Cargo.lock`, `deny.toml`, `THIRD_PARTY_NOTICES.md`, and UI-independent `crates/typst-editor-core` (`core_status`, `normalize_relative_path` seed, unit tests).
- Implemented Milestone M1 Split-View MVP: offline `typst 0.15.1` compiler + `typst-layout` + `typst-render` + `typst-kit` (`embedded-fonts`, `scan-fonts`, no downloader), canonicalized `ProjectRoot` VFS jail, `BufferOverlay`, background coalescing `CompileWorker`, bounded PNG cache, native Open/Save dialogs (`tauri-plugin-dialog`), raw binary IPC PNG preview (`Response` → Blob URLs), CodeMirror 6 Typst highlighting & inline diagnostics, draggable split-view workbench, and keyboard shortcuts (`Ctrl+N/O/S/Shift+S/+/-/0`).
- Activated full SHA-pinned Rust/cargo-deny/pnpm/WebKitGTK verification toolchain in `.github/workflows/ci.yaml` (`M0-WP4`).
- Added thin Vanilla TypeScript + Vite frontend (`frontend/` with `ignore-scripts=true`, Biome, `node --test`, `check-licenses.mjs`, safe DOM rendering without `innerHTML`).
- Added minimal secure Tauri v2 desktop shell (`src-tauri/` with strict `csp`/`devCsp`, `core:default`-only capability, original placeholder icons, and `get_app_status` IPC command).
- Hardened `scripts/verify.*` & `tests/test_scripts.*` for Tauri CSP/override/devCsp checks (`W-01`), expanded Tauri capability/remote/glob checks (`W-02`), case-insensitive secret-file check (`W-03`), CI `: write` scope ban (`W-04`), broader `//` SPDX coverage (`W-05`), and `~/.cargo/bin` PATH auto-discovery.

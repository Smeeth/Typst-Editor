# Third-Party Notices (`THIRD_PARTY_NOTICES.md`)

**Satzwerk** is licensed under the **[GNU General Public License v3.0 or later (`GPL-3.0-or-later`)](./LICENSE)**.

> **Trademark & Brand Notice:** Satzwerk is an independent, unofficial open-source project and is **not affiliated with, sponsored by, or endorsed by Typst GmbH**.

## Apache-2.0 & Permissive Attribution Policy

All direct and transitive dependencies are audited automatically via `cargo-deny` (`deny.toml`) and `frontend/scripts/check-licenses.mjs` for `GPL-3.0-or-later` compatibility. Incompatible licenses (`GPL-2.0-only`, SSPL, Source-Available, Non-Commercial, proprietary, unlicensed) are rejected as CI Blockers.

### Key Direct Rust Dependencies (`Cargo.lock`)

- `typst`, `typst-layout`, `typst-render`, `typst-kit` (`Apache-2.0`) — Typst compiler, layout engine, rasterizer, and offline font discovery (network downloader features disabled)
- `comemo` (`MIT OR Apache-2.0`) — incremental memoization cache
- `serde` (`MIT OR Apache-2.0`) — serialization framework
- `serde_json` (`MIT OR Apache-2.0`) — JSON serialization (`src-tauri` only)
- `thiserror` (`MIT OR Apache-2.0`) — derive macros for structured error types
- `tauri`, `tauri-build`, `tauri-plugin-dialog` (`Apache-2.0 OR MIT`) — cross-platform desktop shell and native Open/Save dialogs (`src-tauri` only)

### Key Direct Frontend Dependencies (`frontend/pnpm-lock.yaml`)

- `@codemirror/view`, `@codemirror/state`, `@codemirror/language`, `@codemirror/lint`, `@codemirror/commands`, `@codemirror/search`, `@lezer/highlight` (`MIT`) — CodeMirror 6 editor
- `@tauri-apps/api`, `@tauri-apps/cli`, `@tauri-apps/plugin-dialog` (`Apache-2.0 OR MIT` / `MIT OR Apache-2.0`) — Tauri v2 IPC client, dialog plugin, and build CLI
- `vite` (`MIT`) — frontend dev server and bundler
- `typescript` (`Apache-2.0`) — static type checker
- `@biomejs/biome` (`MIT OR Apache-2.0`) — formatter and linter

*(Full transitive license texts and upstream Apache-2.0 `NOTICE` files — plus bundled OFL fallback fonts in M2 — will be collected automatically into release bundles during M3 packaging.)*

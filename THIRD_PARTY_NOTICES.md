# Third-Party Notices (`THIRD_PARTY_NOTICES.md`)

**Satzwerk** is licensed under the **[GNU General Public License v3.0 or later (`GPL-3.0-or-later`)](./LICENSE)**.

> **Trademark & Brand Notice:** Satzwerk is an independent, unofficial open-source project and is **not affiliated with, sponsored by, or endorsed by Typst GmbH**.

## Apache-2.0 & Permissive Attribution Policy

All direct and transitive dependencies are audited automatically via `cargo-deny` (`deny.toml`) and `frontend/scripts/check-licenses.mjs` for `GPL-3.0-or-later` compatibility. Incompatible licenses (`GPL-2.0-only`, SSPL, Source-Available, Non-Commercial, proprietary, unlicensed) are rejected as CI Blockers.

### Key Direct Rust Dependencies (`Cargo.lock`)

- `serde` (`MIT OR Apache-2.0`) — serialization framework
- `serde_json` (`MIT OR Apache-2.0`) — JSON serialization (`src-tauri` only)
- `thiserror` (`MIT OR Apache-2.0`) — derive macros for structured error types
- `tauri` / `tauri-build` (`Apache-2.0 OR MIT`) — cross-platform desktop application shell (`src-tauri` only)

### Key Direct Frontend Dependencies (`frontend/pnpm-lock.yaml`)

- `@tauri-apps/api` / `@tauri-apps/cli` (`Apache-2.0 OR MIT`) — Tauri v2 IPC client and build CLI
- `vite` (`MIT`) — frontend dev server and bundler
- `typescript` (`Apache-2.0`) — static type checker
- `@biomejs/biome` (`MIT OR Apache-2.0`) — formatter and linter

*(Full transitive license texts and upstream Apache-2.0 `NOTICE` files — including `typst` crates in M1+ and bundled OFL fallback fonts in M2 — will be collected automatically into release bundles during M3 packaging.)*

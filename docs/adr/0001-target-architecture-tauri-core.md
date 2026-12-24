# ADR-0001: Target Architecture — Tauri v2 + Decoupled `typst-editor-core`

- **Status:** `Accepted`
- **Date:** `2026-12-24`
- **Owners:** Lead System Architect / Maintainer
- **Refs:** `docs/specs.md` (`FR-002`, `FR-003`, `NFR-004`, `NFR-005`), `docs/architecture.md`

## 1. Context

We are building a focused, offline-first, zero-telemetry cross-platform Typst editor prioritizing `Security > Performance > Usability`. The architecture must deliver native desktop ergonomics on Windows, macOS, and Linux, keep attack surface and memory footprint small, and avoid locking the Typst compilation engine to a single UI shell so future Tauri v2 Mobile or Local-First Web/PWA frontends remain feasible.

## 2. Decision

1. Use **Tauri v2** (`src-tauri`, exact version `[PIN_REQUIRED]`) with OS system WebViews (WebView2, WKWebView, WebKitGTK) and a thin frontend layer (`frontend/`).
2. Isolate **all** Typst domain logic (in-memory overlay, canonicalized VFS sandbox, `typst::World`, incremental caching, font/package resolution, async compile/render worker, export, span mapping, diagnostics) inside a standalone, UI-independent Rust crate: **`crates/typst-editor-core`**.
3. Enforce strict unidirectional dependencies: `frontend` → typed IPC / `typst-preview://` → `src-tauri` → pure Rust API → `typst-editor-core`. `typst-editor-core` MUST have zero dependency on `tauri`, WebView crates, or browser DOM APIs and MUST abstract host capabilities behind Rust traits.

## 3. Rejected Alternatives

- **VS Code / Electron Fork (bundled Chromium):** Ships >100 MB runtime with high RAM usage, large inherited CVE/patching burden, massive supply-chain graph, and complex multi-license auditing (`SEC-003` / `T-06`).
- **Pure Web / PWA Wrapper (browser-only):** Lacks native system font enumeration, local project file management, OS save dialogs, and optional Desktop LSP integration; incurs larger WASM download and OPFS browser inconsistencies on day one.
- **Pure Rust Native GUI (`iced` / `egui` / `GPUI`):** Stronger single-language purity, but significantly higher effort to match mature IME, accessibility, screen-reader, complex-script text editing, bidirectional selection, and rich split-view editor ergonomics compared to CodeMirror 6 in a WebView (plus tighter coupling and platform GPU quirks).

## 4. Consequences

- **Security:** OS-maintained system WebViews eliminate stale bundled Chromium risk; `src-tauri` provides strict capability/CSP boundaries around a pure-Rust sandboxed core.
- **Performance:** Small binary/installer footprint, low idle memory, native-speed Rust Typst compilation off the UI thread, and zero IPC Base64 bloat via `typst-preview://`.
- **Usability:** Mature desktop text editing, IME, clipboard, accessibility, and crisp HiDPI rendering while keeping future Mobile/WASM reuse cleanly open.
- **Trade-Offs:** Cross-OS WebView differences (especially Linux WebKitGTK / Wayland DMA-BUF, Windows WebView2 availability, macOS WKWebView custom protocol behavior) require platform-specific testing and documentation.

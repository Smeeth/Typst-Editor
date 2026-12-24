# System & Architecture Concept (`docs/architecture.md`)

> **Status:** Accepted Pre-M0 Architecture (no production code implemented yet). All unverified crate/npm/toolchain versions are marked `[PIN_REQUIRED]`.
> **Priority Hierarchy:** `Security > Performance > Usability`.
> **Related ADRs:** [ADR-0001](./adr/0001-target-architecture-tauri-core.md) | [ADR-0002](./adr/0002-frontend-editor-and-lsp-strategy.md) | [ADR-0003](./adr/0003-license-trademark-and-supply-chain.md) | [ADR-0004](./adr/0004-security-permissions-and-isolation.md).

## 1. Layered Architecture & Dependency Direction

Strict unidirectional layering ensures the Typst domain core remains UI-independent, testable without a WebView, and portable to future targets (Mobile or WASM/PWA).

```mermaid
flowchart TB
  subgraph UI["frontend (WebView — Thin UI Layer)"]
    CM["CodeMirror 6 Editor<br/>(Highlight, Diagnostics, Keymaps)"]
    PV["Preview Viewport<br/>(Canvas/Img Tiles, Zoom, Pan)"]
    TREE["Workspace UI & Settings<br/>(Project Tree, Export, Status)"]
  end

  subgraph SHELL["src-tauri (Tauri v2 Desktop Shell)"]
    IPC["Typed IPC Commands & Events<br/>(Validated DTOs, Generation IDs)"]
    PROTO["Custom Protocol<br/>typst-preview:// (PNG Tiles)"]
    CAPS["Capabilities, Strict CSP<br/>& Native File Dialogs"]
    LSP["Optional Tinymist LSP Bridge<br/>(M3, Desktop Only, Scoped Root)"]
  end

  subgraph CORE["crates/typst-editor-core (Pure Rust Domain Core)"]
    SESS["Session & Buffer Manager<br/>(In-Memory Overlay)"]
    VFS["Canonicalized VFS Jail<br/>(Traversal & Symlink Defense)"]
    COMP["Async Compile/Render Worker<br/>(comemo Cache, Cancellation)"]
    FONT["Font & Offline Package Store<br/>(System/Project/@local/@preview)"]
    EXP["Export & Span Sync Engine<br/>(PDF / PNG / SVG, Jump Mapping)"]
  end

  UI -->|"Typed IPC (no raw FS/shell)"| IPC
  PV -->|"Read-only tile fetch"| PROTO
  IPC --> CAPS
  IPC --> SESS
  IPC -->|"Optional M3"| LSP
  PROTO --> COMP
  SESS --> COMP
  COMP --> VFS
  COMP --> FONT
  COMP --> EXP
```

### Hard Boundary Rules

1. **`crates/typst-editor-core` MUST NOT depend on** `tauri`, WebView crates, browser DOM APIs, or native OS dialog libraries. Platform file access, font discovery, and package directories are injected via traits (`HostFs`, `FontProvider`, `PackageStore`, `Clock`) so Desktop, Mobile, and future `wasm32` hosts provide tailored implementations.
2. **`frontend` MUST NOT access** the filesystem, spawn processes, or make network calls directly. All actions pass through typed, validated Tauri IPC commands scoped to the active project.
3. **`src-tauri` stays thin:** command handlers validate DTOs, check session/project scope, delegate immediately to `typst-editor-core` channels, and return structured errors (never raw OS panic strings or arbitrary paths).

## 2. Target Workspace Layout

```text
typst-editor/
├── Cargo.toml                      # [M0] Workspace root (members: crates/typst-editor-core, src-tauri)
├── Cargo.lock                      # [M0] Committed, consumed with --locked
├── deny.toml                       # [M0] cargo-deny GPLv3+ allowlist, bans & advisory policy
├── crates/
│   └── typst-editor-core/
│       ├── Cargo.toml              # [M0] Pure Rust crate (zero tauri deps)
│       └── src/
│           ├── lib.rs              # Public API facade
│           ├── vfs.rs              # Canonicalized project-root VFS + symlink guard
│           ├── overlay.rs          # In-memory unsaved buffer overlay
│           ├── world.rs            # typst::World implementation
│           ├── fonts.rs            # Lazy font book + bounded size loader
│           ├── packages.rs         # @local & offline @preview store + safe archive checks
│           ├── worker.rs           # Dedicated compile/render worker + cancellation
│           ├── render.rs           # Viewport-prioritized PNG/Pixmap tile rendering
│           ├── export.rs           # PDF / PNG / SVG export pipelines
│           ├── sync.rs             # Span <-> preview position hit-testing
│           ├── diagnostics.rs      # Structured warnings/errors + AST outline fallback
│           └── limits.rs           # Resource caps (timeouts, recursion, cache sizes)
├── src-tauri/
│   ├── Cargo.toml                  # [M0] Tauri v2 host crate
│   ├── tauri.conf.json             # [M0] Strict CSP, window config, zero updater/telemetry
│   ├── capabilities/
│   │   └── default.json            # [M0] Minimal least-privilege permissions
│   └── src/
│       ├── main.rs                 # Desktop entrypoint
│       ├── commands.rs             # Validated IPC commands
│       ├── protocol.rs             # Scoped typst-preview:// PNG tile handler
│       ├── state.rs                # App state wrapping core worker handle
│       └── lsp_bridge.rs           # [M3] Optional Tinymist subprocess bridge (Desktop only)
├── frontend/
│   ├── package.json                # [M0] Minimal deps, check:licenses script
│   ├── pnpm-lock.yaml              # [M0] Committed, --frozen-lockfile --ignore-scripts
│   └── src/
│       ├── main.ts                 # App bootstrap
│       ├── ipc.ts                  # Typed wrapper around Tauri invoke/listen
│       ├── editor/                 # CodeMirror 6 setup, Typst highlighting, diagnostics
│       ├── preview/                # Virtualized HiDPI tile viewport & zoom/pan
│       └── workspace/              # File tree, tabs, export dialog trigger, settings
├── docs/                           # Conception, ADRs, threat model, roadmap
├── .agents/                        # Rules, hooks, auditor, skills
├── scripts/                        # verify.*, worktree.*, agent-guard.py, check-ci.py
└── tests/                          # Self-tests (plus core integration tests in crates/)
```

## 3. Typst Integration Strategy

### 3.1 In-Memory Compilation Overlay (`overlay.rs` + `world.rs`)

- Unsaved editor buffers reside in RAM inside a `RwLock`/message-owned `OverlayMap` keyed by normalized project-relative `VirtualPath`.
- When `typst::World::source` or `World::file` resolves a path:
  1. Check the in-memory overlay first (enabling instant live preview without disk writes on every keystroke).
  2. Otherwise resolve via the canonicalized VFS jail (`vfs.rs`) against the opened project root (rejecting traversal, symlink escapes, NUL bytes, and disallowed device paths).
- Each compilation snapshot captures an immutable `generation_id` and buffer snapshot so background compilation never races with active typing.

### 3.2 Incremental Caching & Cooperative Cancellation (`worker.rs`)

- Leverage Typst's `comemo` incremental memoization cache across compiles, periodically evicting stale entries to satisfy bounded-memory targets (`NFR-004`).
- Cache parsed `SyntaxNode` / `Source` files, raw binary `Bytes` (images/data), and `FontSlot` descriptors keyed by canonical path + content hash / mtime.
- Apply an adaptive debounce window on text edits (default tuned in M1; user-configurable in M2).
- When a new edit arrives while a compile is running, increment `latest_generation_id` and discard stale outputs before emitting events to the UI. (Cooperative timeout/recursion guards prevent runaway documents from stalling the worker thread permanently.)

### 3.3 Font Management (`fonts.rs`)

- Three layered font sources with deterministic priority:
  1. **Project-local font directories** (explicitly configured relative to project root, validated via VFS jail).
  2. **System fonts** (loaded lazily via metadata scan; full font bytes read only when matched by Typst text shaping).
  3. **Small bundled OFL fallback font set** (bundled in M2 for reproducible cross-OS rendering, especially Linux/Flatpak, with exact licenses preserved in `THIRD_PARTY_NOTICES.md`).
- Enforce maximum single-font file size and maximum scanned font count to limit parser memory/DoS exposure.

### 3.4 Offline Package Handling (`packages.rs`)

- **`@local` packages:** Resolved from a validated local package root (project-local or OS user data dir), still canonicalized against symlink escapes.
- **`@preview` packages:** Strictly **offline-only default** (`Network-Default-Deny`) in M1/M2.
  - Resolve solely from the local pre-populated Typst package cache or validated manual offline `.tar.gz` import (zip-slip/size/entry-count limits enforced); missing packages return an actionable diagnostic listing the exact missing package ID.
  - Any future opt-in online package download requires a dedicated ADR and explicit per-action user consent (never triggered silently during typing/opening an untrusted `.typ` file).

### 3.5 Asynchronous Non-Blocking Preview Rendering (`render.rs` + `protocol.rs`)

- **Dedicated worker thread:** All Typst compilation, layout, and rasterization run on a dedicated background Rust thread/pool outside the Tauri main/UI thread.
- **Why PNG/Pixmap tiles via custom protocol (`typst-preview://`) instead of inline SVG or Base64 IPC:**
  - **Security:** Untrusted `.typ` content cannot inject malicious SVG elements, CSS, foreignObject, or script gadgets into the WebView DOM (`SEC-005`).
  - **Performance:** Binary HTTP-like streaming over `typst-preview://tile/<gen>/<page>/<dpi>` avoids large JSON/Base64 IPC serialization overhead and keeps WebView scrolling GPU-friendly.
- **Viewport-priority lazy rendering:** Compile produces page metadata (count, dimensions in pt) first; only visible pages (+ small prefetch margin) are rasterized at current zoom/HiDPI scale (`devicePixelRatio`). Stale generation tile requests cancel/return 404 cleanly.

### 3.6 Export Pipeline (`export.rs`)

- Triggered exclusively by explicit user action + native OS Save dialog (`src-tauri` passes a one-shot approved destination handle/path to the export job).
- Supported formats (M2):
  - **PDF:** `typst-pdf` (`[PIN_REQUIRED]`).
  - **PNG:** `typst-render` (`[PIN_REQUIRED]`, configurable DPI and page range).
  - **SVG:** `typst-svg` (`[PIN_REQUIRED]`, written directly to disk as export file, **never** mounted raw into the editor DOM).
- Export writes atomically via temp file + rename inside the target directory after verifying writable permissions.

### 3.7 Bidirectional Code-Preview Sync (`sync.rs`)

- **Preview → Source (`Jump::Source`):** Click coordinates `(page, x_pt, y_pt)` inside the preview viewport map through Typst's `PagedDocument` / `Frame` tree to the innermost `typst::syntax::Span`, resolved to `(relative_file, byte_range, line, col)` and emitted to CodeMirror 6.
- **Source → Preview (`Jump::Position`):** Caret `Span` lookup resolves bounding box `(page, x_pt, y_pt)` in the latest compiled frame and scrolls/highlights the target overlay box on the preview viewport without mutating the rendered tile image.

## 4. Frontend Editor & Language Intelligence Strategy

### 4.1 Editor Widget Evaluation

| Criterion | CodeMirror 6 *(Recommended)* | Monaco Editor | Custom `<textarea>` / `contenteditable` |
| :--- | :--- | :--- | :--- |
| Bundle size & startup | Small, modular tree-shakable packages | Large (VS-Code heritage, heavy WebWorkers) | Tiny |
| Mobile / touch & WebKitGTK | Strong native/touch ergonomics | Known issues on mobile & older WebKitGTK | Fragile IME/selection |
| Custom Typst grammar & diagnostics | First-class (`@codemirror/language`, `@codemirror/lint`) | Monarch grammar possible, heavier setup | Prohibitive effort |
| Supply chain & license | Minimal MIT packages (`[PIN_REQUIRED]`) | Larger dependency tree, MIT (`[PIN_REQUIRED]`) | Minimal |
| Maintainer complexity | Low–Moderate | High | Very High (reinventing editing) |

**Choice:** **CodeMirror 6** (see [ADR-0002](./adr/0002-frontend-editor-and-lsp-strategy.md)). Exact package versions are `[PIN_REQUIRED]`.

### 4.2 Diagnostics & Keyboard-First Workflows

- Inline squiggles + gutter markers fed directly by structured `typst-editor-core` diagnostics (file, span, severity, message, hints).
- Toggleable, keyboard-navigable diagnostics panel (filter errors/warnings, Enter/Click jumps to exact source span across files).
- Core shortcuts: open/save/new, compile/export, toggle preview/tree/diagnostics, jump-to-preview, zoom reset, next/prev diagnostic.

### 4.3 Phased Language Intelligence (Fallback First, Optional LSP in M3)

- **M1 / M2 — Zero-Subprocess Core Fallback:** `typst-editor-core` provides syntax highlighting tokens (via Typst's own AST/lexer or Lezer grammar — evaluated in M1), compiler diagnostics, heading/document outline, and basic local symbol/label jumps with **zero** external subprocess requirement.
- **M3 — Optional Tinymist LSP (Desktop Only):** Opt-in integration of **Tinymist** (Apache-2.0, `[PIN_REQUIRED]`) communicating over stdio JSON-RPC through `src-tauri/src/lsp_bridge.rs`:
  - Scoped strictly to the opened project root (no arbitrary parent directory traversal).
  - Bundled/discovered explicitly via user setting (verified binary hash when bundled; never silently downloaded from the internet).
  - If Tinymist is disabled, missing, or crashes, the editor degrades gracefully back to the native `typst-editor-core` fallback.

## 5. Platform Matrix & Future Portability

| Target | WebView / Runtime | Priority | Strengths | Known Quirks & Constraints |
| :--- | :--- | :--- | :--- | :--- |
| **Windows** (x64, ARM64) | WebView2 (Chromium-based) | **Primary (M1+)** | Fast canvas/PNG rendering, consistent CSS/ES support, strong IME | WebView2 Runtime availability check on minimal installs; Windows path casing, `\` separators, UNC/device path edge cases (`\\?\`, `CON`, `NUL`), NTFS symlinks/junctions |
| **macOS** (Apple Silicon, Intel) | WKWebView (WebKit) | **Primary (M1+)** | Lightweight system runtime, crisp Retina scaling, smooth scrolling | Custom protocol CORS/header quirks (`typst-preview://`); sandboxed app notarization & signing overhead for distribution; font fallback differences |
| **Linux** (x64, ARM64) | WebKitGTK | **Primary (M1+)** | Native system integration, open ecosystem | **Wayland / NVIDIA DMA-BUF rendering bugs** (may require documenting `WEBKIT_DISABLE_DMABUF_RENDERER=1` workaround), HiDPI fractional scaling variance, distro WebKitGTK version skew, fontconfig discovery inside Flatpak/AppImage portals |
| **iOS / iPadOS / Android** (Tauri v2 Mobile) | WKWebView / Android WebView | **Future (Post-M3)** | Shared `typst-editor-core` + `frontend` possible | Scoped storage / Document Picker / SAF (no raw POSIX directory walks); no arbitrary sidecar subprocesses (Tinymist unusable on iOS); stricter RAM limits; **critical legal blocker: Apple App Store terms conflict with `GPL-3.0-or-later`** (see [ADR-0003](./adr/0003-license-trademark-and-supply-chain.md)) |
| **Local-First Web / PWA** | Browser WASM + WebWorker + OPFS | **Future (Post-M3)** | Zero-install tryout; `typst-editor-core` compiles to `wasm32` | No native system font enumeration (requires curated downloadable/local font picker); OPFS / File System Access API browser variance; larger initial WASM download; offline caching via Service Worker |

## 6. Automated Quality, Security & License Gates

| Gate | Local Pre-Commit / Dev | `scripts/verify.*` (L1) | Dual-Forge CI (GitHub / Codeberg) | Timing |
| :--- | :--- | :--- | :--- | :--- |
| Secret Scanning | `gitleaks` SHA-pinned hook | `gitleaks` / fallback regex | MIT `ghcr.io/gitleaks/gitleaks` `@sha256` | Active now |
| Hygiene & Pinning | `pre-commit-hooks` SHA-pinned | JSON/YAML/TOML, no `:latest`, SHA/digest pins, `permissions: contents: read` | Same via `./scripts/verify.sh` | Active now |
| License & SPDX | 3-line SPDX header (`#` & `//`) | Canonical GPLv3 `LICENSE` SHA-256 + SPDX header checks | Same | Active now |
| Rust Format / Lint / Test | Optional local hook | `cargo fmt --all -- --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo test --workspace` | Same (`[PIN_REQUIRED]` toolchain) | Activates M0 |
| Rust License / Advisories | `cargo deny check` | `cargo deny check` (when `deny.toml` exists) | Same (`cargo-deny` `[PIN_REQUIRED]`) | Activates M0 |
| Frontend Checks | `pnpm run typecheck && lint` | Guarded `typecheck`, `lint`, `test` | Same (`pnpm --frozen-lockfile --ignore-scripts`) | Activates M0 |
| JS License Audit | `pnpm run check:licenses` | Guarded `check:licenses` script | Same (blocks non-GPLv3+ licenses) | Activates M0 |
| Tauri CSP / Capabilities | Manual Tier-2 review | Deterministic check in `verify.*` (non-null CSP, no `unsafe-eval`, no wildcard perms) | Same + L2 `auditor` review | Active (tests) / M0 |
| Cross-OS Desktop Matrix | Local dev builds | N/A | Windows/macOS/Linux build check | Planned M3 |

# Discovery Question Bank — Typst Editor (Tauri v2)

Ask only unanswered questions; skip anything already settled in `docs/`.

## 1. Goal, Scope & Non-Goals

- What exact problem is solved and which layer owns it (`typst-editor-core` vs. `src-tauri` vs. `frontend`)?
- What is explicitly **out of scope** for this work package?
- Does this keep `typst-editor-core` free of Tauri/WebView/DOM dependencies?

## 2. Security, Threat Model & Licensing (Priority 1)

- What untrusted data crosses trust boundaries (`.typ` files, relative imports, images, `@preview`/`@local` packages, fonts, IPC payloads, LSP messages)?
- Does this add/change any Tauri v2 capability, CSP directive, custom protocol, or subprocess?
- Are path traversal, symlink escapes, archive bombs, and compile/render resource ceilings enforced?
- Does this introduce any outbound network call or violate zero-telemetry / offline-first rules?
- Are all proposed Cargo/npm dependencies and assets `GPL-3.0-or-later` compatible (Apache-2.0 `NOTICE` preserved; no `GPL-2.0-only`, SSPL, Source-Available, or Non-Commercial)?
- Does naming, iconography, or copy respect Typst Brand Guidelines?

## 3. Performance & Runtime (Priority 2)

- Does heavy work (compiling, font scanning, rendering, export) run off the UI/main thread with cancellation?
- Are incremental caching, bounded memory, and deterministic offline execution preserved?
- Which targets are affected (Windows WebView2, macOS WKWebView, Linux WebKitGTK, future Mobile/WASM)?

## 4. Usability & Verification (Priority 3)

- What typed IPC contract, diagnostic format, or keyboard workflow is expected?
- Which automated L1/L2 checks prove every acceptance criterion?

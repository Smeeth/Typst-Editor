# ADR-0002: Minimal Frontend Stack, CodeMirror 6 & Phased LSP Strategy

- **Status:** `Accepted`
- **Date:** `2026-12-24`
- **Owners:** Lead System Architect / Maintainer
- **Refs:** `docs/specs.md` (`FR-003`, `FR-005`, `SEC-003`, `NFR-004`), `docs/architecture.md`

## 1. Context

The WebView frontend must remain thin, fast, easy to audit for `GPL-3.0-or-later` compliance, free of bloated dependency trees, and resilient when editing offline without external processes. It needs reliable Typst syntax highlighting, inline compiler diagnostics, keyboard-first workflows, and a clear path to full IDE-like intelligence (autocomplete, hover, go-to-definition) without forcing heavy subprocess dependencies into M1.

## 2. Decision

1. **Thin Frontend Base:** Build `frontend/` with **Vanilla TypeScript + Vite** (`[PIN_REQUIRED]`, zero runtime UI framework) to minimize bundle size, attack surface, and npm supply-chain complexity.
2. **Editor Widget:** Standardize on **CodeMirror 6** (`[PIN_REQUIRED]`, MIT-licensed modular packages) for syntax highlighting, inline diagnostics (`@codemirror/lint`), gutter markers, keymaps, and accessibility.
3. **Phased Language Intelligence (Core-First, Optional Tinymist LSP in M3):**
   - **M1 / M2:** Zero-subprocess native intelligence from `typst-editor-core` (syntax tokens, compiler diagnostics, heading outline, basic local symbol jumps).
   - **M3 (Desktop Only, Opt-In):** Optional integration of **Tinymist** (Apache-2.0, `[PIN_REQUIRED]`) over stdio JSON-RPC in `src-tauri/src/lsp_bridge.rs`, strictly scoped to the opened project root, with graceful fallback to `typst-editor-core` whenever disabled, missing, or unavailable (e.g., Mobile/WASM).

## 3. Rejected Alternatives

- **Monaco Editor:** Heavy bundle size, WebWorker complexity, poorer touch/WebKitGTK ergonomics, and larger transitive dependency surface compared to CodeMirror 6.
- **Heavy SPA / UI Framework Stacks (React / Next.js / Svelte 5):** Unnecessary runtime or compiler/tooling abstraction and larger transitive npm surface for a focused single-window document editor (`Security > Performance > Usability`); Vanilla TypeScript + Vite keeps `frontend/` maximally auditable.
- **Mandatory Tinymist LSP from Day 1 (M1):** Couples MVP delivery to external binary packaging, cross-OS signing, sidecar permissions, and subprocess threat surface (`TB-4`), and breaks parity with non-subprocess targets (iOS/WASM).
- **Custom `<textarea>` / `contenteditable` Editor:** Prohibitive maintenance cost for undo/redo history, IME composition, multi-cursor/selection, indentation, and diagnostics.

## 4. Consequences

- **Security:** Minimal npm dependency tree shrinks supply-chain and XSS surface (`T-04`, `T-06`); deferring Tinymist keeps M1/M2 completely free of child-process execution.
- **Performance:** Sub-second WebView startup, low memory overhead, and smooth keystroke latency independent of Rust compiler load.
- **Usability:** Crisp, accessible editing and immediate diagnostics in M1; full LSP intelligence available opt-in on Desktop in M3 without punishing users who want zero sidecars.
- **Trade-Offs:** M1/M2 lacks full semantic autocomplete until M3 Tinymist integration lands.

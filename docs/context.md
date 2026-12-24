# Project Context (`docs/context.md`)

> Immutable project foundation. Edit only on fundamental mission, scope, stack, or trust-boundary shifts.

## 1. Mission

- **Project:** **Satzwerk** — Independent Offline Editor for Typst (crate slug: `typst-editor-core`).
- **Problem:** Writers, researchers, and technical authors need a fast, focused, privacy-respecting, **offline-first** desktop editor for Typst documents without installing a heavy VS-Code/Electron fork or relying on cloud services.
- **Target Users:** Students, scientists, engineers, and technical writers authoring `.typ` projects locally on Windows, macOS, and Linux.
- **Success Metrics:**
  - Zero outbound network calls and zero telemetry in default operation.
  - Non-blocking typing and incremental preview rendering on multi-page documents.
  - 100% `GPL-3.0-or-later`-compatible dependency graph enforced automatically in CI.
  - Clean compilation of `crates/typst-editor-core` with zero Tauri/WebView/DOM dependencies.

## 2. Priority Hierarchy

**`Security > Performance > Usability`** — higher tier wins every trade-off.

## 3. Scope & Non-Goals

- **In Scope:**
  - Native desktop editor on Windows (WebView2), macOS (WKWebView), and Linux (WebKitGTK) via Tauri v2.
  - Decoupled, UI-independent Rust core (`crates/typst-editor-core`) encapsulating Typst compilation, canonicalized VFS sandbox, caching, font/package management, preview rendering, export, and span mapping.
  - Split-view editor with live preview, inline compiler diagnostics, project tree, font selection, offline package handling, PDF/PNG/SVG export, and optional Desktop LSP integration (Tinymist) in M3.
- **Non-Goals:**
  - Cloud accounts, real-time collaborative editing server, or mandatory internet access.
  - Telemetry, analytics, crash-upload SDKs, or auto-updater endpoints enabled by default.
  - Forking VS Code, bundling Electron/Chromium, or building a general-purpose multi-language IDE.
  - Official Typst GmbH branding or endorsement claims.

## 4. Target Repository & Workspace Layout

```text
.
├── AGENTS.md                       # Root agent entry point (no frontmatter, <= 70 L)
├── .agents/                        # Rules, hooks.json, auditor agent, skills
├── .github/workflows/ci.yaml       # GitHub Actions CI (SHA/digest-pinned)
├── .forgejo/workflows/ci.yaml      # Codeberg/Forgejo CI (SHA/digest-pinned)
├── .vscode/                        # Shared editor recommendations & settings
├── crates/
│   └── typst-editor-core/          # [M0+] UI-independent Rust domain crate
├── src-tauri/                      # [M0+] Tauri v2 shell, IPC, CSP, capabilities/
├── frontend/                       # [M0+] Thin WebView UI + CodeMirror 6
├── docs/                           # Living documentation, ADRs, PRPs
├── scripts/                        # Dual-OS verify, worktree, guard, CI inspector
└── tests/                          # Dual-OS script & hook self-tests
```

## 5. Tech Stack & Runtime

| Layer | Selection | Version / Pin Status | ADR |
| :--- | :--- | :--- | :--- |
| Domain Core | Rust crate `typst-editor-core` (`typst`, `typst-render`, `typst-pdf`, `typst-svg`, `comemo`) | `[PIN_REQUIRED]` (local `rustc 1.91.1`, `cargo 1.91.1`, `rustfmt`, `clippy` verified) | `docs/adr/0001-target-architecture-tauri-core.md` |
| Desktop Shell | Tauri v2 (`src-tauri`) | `[PIN_REQUIRED]` | `docs/adr/0001-target-architecture-tauri-core.md` |
| Frontend Base | **Vanilla TypeScript + Vite** (zero runtime UI framework) | `[PIN_REQUIRED]` (`node v25.4.0`, `pnpm 10.22.0` detected locally) | `docs/adr/0002-frontend-editor-and-lsp-strategy.md` |
| Editor Widget | CodeMirror 6 | `[PIN_REQUIRED]` | `docs/adr/0002-frontend-editor-and-lsp-strategy.md` |
| Language Intel | Native `typst-editor-core` AST/diagnostics (M1/M2) + optional Tinymist LSP (M3, Desktop) | `[PIN_REQUIRED]` | `docs/adr/0002-frontend-editor-and-lsp-strategy.md` |
| Fonts & Packages | System + project fonts + small OFL fallback font set (M2); strict offline-only `@preview` default | OFL set `[PIN_REQUIRED]` | `docs/adr/0003-license-trademark-and-supply-chain.md`, `docs/adr/0004-security-permissions-and-isolation.md` |
| License / Supply Chain | `GNU GPL-3.0-or-later`, `cargo-deny`, JS lockfile license audit, `gitleaks` | Gitleaks `v8.30.1` pinned; `cargo-deny` `[PIN_REQUIRED]` | `docs/adr/0003-license-trademark-and-supply-chain.md` |
| Dev OS / Forges | WSL2 Ubuntu (`bash`) + Windows PowerShell 7+ (`pwsh`); **Codeberg primary + GitHub mirror** | Active template baseline | `docs/adr/0001-target-architecture-tauri-core.md` |

## 6. Trust Boundaries, License & Brand Rules

- **Trust Boundaries:** All `.typ` files, relative imports/assets, fonts, `@preview`/`@local` packages, WebView IPC payloads, and LSP stdout/stderr messages are **untrusted**.
- **Secrets & Telemetry:** Zero runtime secrets, zero telemetry, network default-deny. Dev `.env` is gitignored and blocked by `.agents/hooks.json`.
- **License:** `GNU GPL-3.0-or-later` ([LICENSE](../LICENSE)). Direct and transitive deps must be GPLv3+-compatible (Apache-2.0 `NOTICE` preserved; `GPL-2.0-only`, SSPL, Source-Available, and Non-Commercial forbidden).
- **Brand:** Independent, unofficial project; comply strictly with the official Typst Brand Guidelines (no Typst logos or endorsement wording).

## 7. References

`AGENTS.md` | `docs/specs.md` | `docs/architecture.md` | `docs/threat_model.md` | `docs/roadmap.md` | `docs/task_on_hand.md` | `docs/development_log.md` | `docs/adr/` | `docs/prp/`

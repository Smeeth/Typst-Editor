# Satzwerk

**A focused, offline-first, zero-telemetry cross-platform desktop editor for [Typst](https://typst.app/) documents — built on Tauri v2 and a UI-independent Rust core.**

[![CI Verification Gate](https://github.com/Smeeth/Typst-Editor/actions/workflows/ci.yaml/badge.svg)](https://github.com/Smeeth/Typst-Editor/actions/workflows/ci.yaml)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue.svg)](./LICENSE)
[![Status: Pre-M0 Foundation](https://img.shields.io/badge/status-pre--M0%20foundation-informational.svg)](./docs/roadmap.md)

> **Trademark & Brand Notice:** Satzwerk is an independent, unofficial open-source project licensed under `GNU GPL-3.0-or-later`. It is **not affiliated with, sponsored by, or endorsed by Typst GmbH**. Name, logo, and icons follow the official Typst Brand Guidelines.

---

## Project Status

Satzwerk is currently in **Pre-M0 (Accepted Foundation & Architecture)**. The repository foundation, security policies, Architecture Decision Records (`ADR-0001`–`0004`), threat model, dual-forge CI verification gate, and isolated milestone roadmap are complete and verified. **No application binaries or production code exist yet** — Milestone M0 kicks off the Rust workspace, thin frontend skeleton, and minimal Tauri v2 shell.

---

## Why Satzwerk?

Writers, researchers, and engineers authoring Typst projects locally deserve a fast, distraction-free desktop editor without shipping a heavy Chromium/Electron fork or trusting cloud services with unpublished documents.

**Priority hierarchy:** **`Security > Performance > Usability`**

| Guarantee | How Satzwerk Enforces It |
| :--- | :--- |
| **Offline-First & Zero Telemetry** | Zero outbound network calls, zero analytics, zero crash-upload beacons, and strict offline-only `@preview` package resolution by default (M1/M2). |
| **Zero-Trust `.typ` Isolation** | All document reads (`#import`, `#include`, `#image`, `#read`, etc.) go through a single canonicalized VFS jail inside `crates/typst-editor-core` blocking path traversal and symlink escapes (`SEC-004`). |
| **Least-Privilege Tauri v2 Shell** | Explicit non-null strict CSP (no `unsafe-eval`, no external origins), scoped per-window capabilities (no `fs:allow-all`), and binary PNG tile preview via `typst-preview://` instead of inline SVG DOM injection (`SEC-005`). |
| **Minimal Supply Chain** | Thin **Vanilla TypeScript + Vite + CodeMirror 6** frontend, committed lockfiles (`Cargo.lock`, `pnpm-lock.yaml`), SHA/digest-pinned CI workflows, and automated `gitleaks` secret scanning (`SEC-001`, `SEC-002`). |
| **Verifiable Copyleft (`GPL-3.0-or-later`)** | Automated `cargo-deny` + JS lockfile license gates allowing only GPLv3+-compatible dependencies while preserving Apache-2.0 `NOTICE` attributions (`SEC-003`). |

---

## Target Architecture (3 Layers)

Strict unidirectional dependencies keep the Typst compilation engine completely independent of Tauri, WebViews, or browser DOM APIs — enabling native desktop today (Windows, macOS, Linux) and clean portability later.

```mermaid
flowchart TB
  subgraph UI["frontend (Vanilla TS + Vite + CodeMirror 6)"]
    CM["Editor, Highlighting & Diagnostics"]
    PV["Virtualized PNG Preview Viewport"]
  end

  subgraph SHELL["src-tauri (Tauri v2 Desktop Shell)"]
    IPC["Typed IPC & Native Dialogs"]
    PROTO["typst-preview:// Custom Protocol"]
    CAPS["Capabilities, Strict CSP & Optional M3 LSP"]
  end

  subgraph CORE["crates/typst-editor-core (Pure Rust)"]
    VFS["Canonicalized VFS Jail & Overlay"]
    COMP["Async Compile/Render Worker (comemo)"]
    FONT["Fonts, Offline Packages & Export"]
  end

  CM -->|"Typed IPC"| IPC
  PV -->|"Binary PNG Tiles"| PROTO
  IPC --> CAPS
  CAPS --> VFS
  PROTO --> COMP
  VFS --> COMP
  COMP --> FONT
```

**Dual-forge CI setup:** GitHub Actions (`.github/workflows/ci.yaml`) and Codeberg/Forgejo Actions (`.forgejo/workflows/ci.yaml`) both delegate verification to `./scripts/verify.sh` and digest-pinned MIT Gitleaks OCI scanning.

---

## Roadmap

| Milestone | Scope | Status |
| :--- | :--- | :--- |
| **M0 — Foundation** | Rust workspace (`typst-editor-core`), `deny.toml`, Vanilla TS + Vite skeleton & JS license gate, minimal Tauri v2 shell with strict CSP/capabilities, CI toolchain activation | Next |
| **M1 — Split-View MVP** | Canonicalized VFS jail, in-memory overlay, async compile/render worker, CodeMirror 6 split-view, `typst-preview://` live PNG preview, clickable diagnostics | Planned |
| **M2 — Daily-Driver Editor** | Scoped project tree, system/project fonts + small OFL fallback font set, offline `@local`/`@preview` management, PDF/PNG/SVG export, local settings | Planned |
| **M3 — Intelligence & Packaging** | Span-based bidirectional code-preview sync, optional opt-in Tinymist LSP (Desktop), reproducible desktop builds & `THIRD_PARTY_NOTICES.md` bundling | Planned |

See [docs/roadmap.md](./docs/roadmap.md) for the full isolated work-package breakdown (`M0-WP1`–`WP4`, `M1-WP1`–`WP6`).

---

## Documentation & ADRs

| Document | Purpose |
| :--- | :--- |
| [docs/context.md](./docs/context.md) | Mission, target users, scope, non-goals, workspace layout |
| [docs/specs.md](./docs/specs.md) | Single Source of Truth for `SEC-*`, `FR-*`, and `NFR-*` requirements |
| [docs/architecture.md](./docs/architecture.md) | Layer model, Typst integration, editor/LSP strategy, platform matrix |
| [docs/threat_model.md](./docs/threat_model.md) | Trust boundaries, attack vectors, concrete mitigations |
| [docs/roadmap.md](./docs/roadmap.md) | Milestones M0–M3 and isolated work packages |
| [docs/adr/0001](./docs/adr/0001-target-architecture-tauri-core.md) | Target architecture: Tauri v2 + decoupled `typst-editor-core` |
| [docs/adr/0002](./docs/adr/0002-frontend-editor-and-lsp-strategy.md) | Vanilla TS + Vite, CodeMirror 6 & phased LSP strategy |
| [docs/adr/0003](./docs/adr/0003-license-trademark-and-supply-chain.md) | `GPL-3.0-or-later`, Apache-2.0 `NOTICE`, brand guidelines & supply chain |
| [docs/adr/0004](./docs/adr/0004-security-permissions-and-isolation.md) | Tauri capabilities, strict CSP, VFS jail & offline-only default |
| [CONTRIBUTING.md](./CONTRIBUTING.md) | Branch/worktree workflow, SPDX headers, license rules, 3-layer gate |
| [SECURITY.md](./SECURITY.md) | Vulnerability reporting & enforced security controls |
| [CHANGELOG.md](./CHANGELOG.md) | Notable project changes |

---

## Local Verification & Development Workflow

All feature work happens in isolated Git worktrees (`.worktrees/<task>`), never directly on `main`. Both Linux/WSL2 and Windows PowerShell 7+ are first-class:

| Operation | Linux / WSL2 (`bash`) | Windows PowerShell 7+ (`pwsh`) |
| :--- | :--- | :--- |
| Layer-1 Verify | `./scripts/verify.sh [--strict] [--gitleaks-external]` | `pwsh -File ./scripts/verify.ps1 [-Strict] [-GitleaksExternal]` |
| Script Self-Tests | `./tests/test_scripts.sh` | `pwsh -File ./tests/test_scripts.ps1` |
| Create Worktree | `./scripts/worktree.sh create <task> <branch> main` | `pwsh -File ./scripts/worktree.ps1 create <task> <branch> main` |
| List / Status | `./scripts/worktree.sh list` / `status <task>` | `pwsh -File ./scripts/worktree.ps1 list` / `status <task>` |
| Remove Worktree | `./scripts/worktree.sh remove <task>` | `pwsh -File ./scripts/worktree.ps1 remove <task>` |
| Inspect GitHub CI | `python3 ./scripts/check-ci.py --limit 3 --logs` | `python ./scripts/check-ci.py --limit 3 --logs` |

Enable the Conventional Commits template locally:

```sh
git config commit.template .gitmessage
```

---

## License

Satzwerk is licensed under the **[GNU General Public License v3.0 or later (`GPL-3.0-or-later`)](./LICENSE)**.

Every direct and transitive dependency must be GPLv3+-compatible (e.g., `MIT`, `BSD-2-Clause`, `BSD-3-Clause`, `Apache-2.0` with preserved `NOTICE` files, `ISC`, `Zlib`, `Unicode-3.0`, `MPL-2.0`). Incompatible licenses (`GPL-2.0-only`, SSPL, Source-Available, Non-Commercial) are rejected automatically. See [CONTRIBUTING.md](./CONTRIBUTING.md) and [SECURITY.md](./SECURITY.md) for details.

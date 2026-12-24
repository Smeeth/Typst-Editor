# Satzwerk — Offline Cross-Platform Editor for Typst (Tauri v2)

> **Status:** Pre-M0 Foundation Accepted (ready for Milestone M0). No production application code has been written yet.

**Satzwerk** is a focused, **offline-first**, **zero-telemetry** cross-platform desktop editor for Typst documents built on **Tauri v2**, a thin **Vanilla TypeScript + Vite + CodeMirror 6** frontend, and a strictly decoupled, UI-independent Rust core (`crates/typst-editor-core`).

> **Trademark & Brand Notice:** Satzwerk is an independent, unofficial open-source project licensed under `GNU GPL-3.0-or-later`. It is **not affiliated with, sponsored by, or endorsed by Typst GmbH**. Name, logo, and icons comply with the official Typst Brand Guidelines.

## Priority Hierarchy

**`Security > Performance > Usability`**

- **Offline-first & zero telemetry:** No outbound network requests by default; no analytics or crash reporting.
- **Zero-Trust:** Untrusted `.typ` documents, relative imports/assets, and WebView IPC are isolated by strict canonicalized paths, Tauri v2 capabilities, and CSP.
- **Minimal supply chain:** Pinned lockfiles, immutable CI SHA/digest pins, and automated license gates.

## Target Architecture (3 Layers)

```text
frontend (Vanilla TypeScript + Vite + CodeMirror 6)
        │  typed, validated Tauri v2 IPC + custom typst-preview:// protocol
src-tauri (Tauri v2 shell, capabilities, CSP, dialogs, optional M3 LSP)
        │  pure Rust API (async compile/render worker)
crates/typst-editor-core (UI-independent Typst world, VFS jail, caching, export)
```

Dual-forge repository setup: **Codeberg primary + GitHub mirror** (`.forgejo/workflows/ci.yaml` and `.github/workflows/ci.yaml`).

Planned workspace layout: `crates/typst-editor-core/`, `src-tauri/`, `frontend/`, `docs/`, `.agents/`, `scripts/`, `tests/`, `.github/`, `.forgejo/`.

## Documentation Index

| Document | Purpose |
| :--- | :--- |
| [docs/context.md](./docs/context.md) | Mission, scope, non-goals, target layout, stack overview |
| [docs/specs.md](./docs/specs.md) | Single Source of Truth for `SEC-*`, `FR-*`, `NFR-*` requirements |
| [docs/architecture.md](./docs/architecture.md) | Layer model, Typst integration, editor/LSP strategy, platform matrix |
| [docs/threat_model.md](./docs/threat_model.md) | Threat scenarios, trust boundaries, concrete mitigations |
| [docs/roadmap.md](./docs/roadmap.md) | Milestones M0–M3 and isolated work packages for M0 & M1 |
| [docs/adr/](./docs/adr/) | ADRs `0001`–`0004` (architecture, editor/LSP, license/brand, security) |
| [docs/task_on_hand.md](./docs/task_on_hand.md) | Current active state, open decisions, next concrete step |
| [docs/development_log.md](./docs/development_log.md) | Append-only concise project log |

## Dual-OS Verification & Worktree Commands

| Operation | WSL2 / Ubuntu (`bash`) | Windows PowerShell 7+ (`pwsh`) |
| :--- | :--- | :--- |
| Layer-1 Verify | `./scripts/verify.sh [--strict] [--gitleaks-external]` | `pwsh -File ./scripts/verify.ps1 [-Strict] [-GitleaksExternal]` |
| Self-Tests | `./tests/test_scripts.sh` | `pwsh -File ./tests/test_scripts.ps1` |
| Worktree Create | `./scripts/worktree.sh create <task> [branch] [base]` | `pwsh -File ./scripts/worktree.ps1 create <task> [branch] [base]` |
| Worktree List/Status | `./scripts/worktree.sh list` / `status <task>` | `pwsh -File ./scripts/worktree.ps1 list` / `status <task>` |
| Worktree Remove | `./scripts/worktree.sh remove <task>` | `pwsh -File ./scripts/worktree.ps1 remove <task>` |
| Inspect GitHub CI | `python3 ./scripts/check-ci.py --limit 3 --logs` | `python ./scripts/check-ci.py --limit 3 --logs` |

## License

Licensed under **`GNU GPL-3.0-or-later`** ([LICENSE](./LICENSE)). All direct and transitive dependencies must be GPLv3+-compatible (Apache-2.0 `NOTICE` files preserved; `GPL-2.0-only`, SSPL, Source-Available, and Non-Commercial excluded). See [CONTRIBUTING.md](./CONTRIBUTING.md) and [SECURITY.md](./SECURITY.md).

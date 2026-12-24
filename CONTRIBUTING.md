# Contributing (`CONTRIBUTING.md`)

All contributions—human or AI-assisted—must comply with `AGENTS.md` and the priority order **`Security > Performance > Usability`**.

## 1. License, Compatibility & Brand Guidelines (`GPL-3.0-or-later`)

- This project is licensed under **`GPL-3.0-or-later`** ([LICENSE](./LICENSE)).
- By submitting a pull request or patch, you confirm you have the right to contribute the work and agree that your contribution is licensed under **`GPL-3.0-or-later`**.
- **Compatibility Blocker:** All direct and transitive Cargo/npm dependencies, copied snippets, and third-party assets MUST be compatible with `GPL-3.0-or-later` (e.g., `MIT`, `BSD-2-Clause`, `BSD-3-Clause`, `Apache-2.0` with preserved `NOTICE` files, `ISC`, `Zlib`, `Unicode-3.0`, `MPL-2.0`). **`GPL-2.0-only`, SSPL, Source-Available, Non-Commercial**, proprietary, and unlicensed code are rejected as **Blockers**.
- **Typst Brand Guidelines:** Do not use Typst GmbH logos, icons, or confusingly similar names suggesting official endorsement.
- **3-Line File Header:** Every source or script file must start (after shebang or `#Requires`) with:
  - Scripts (`scripts/`, `tests/`): `# <relative-path>`, `# <one-line purpose>`, `# SPDX-License-Identifier: GPL-3.0-or-later`
  - Rust / TS / JS (`crates/`, `src-tauri/src/`, `frontend/src/`): `// <relative-path>`, `// <one-line purpose>`, `// SPDX-License-Identifier: GPL-3.0-or-later`

## 2. Branch, Worktree & Commit Workflow

1. Never develop Tier 1/2 changes directly on `main`. Isolate work under `.worktrees/<task>`:
   - WSL2 / Ubuntu: `./scripts/worktree.sh create <task> <type>/<task> main`
   - PowerShell 7+: `pwsh -File ./scripts/worktree.ps1 create <task> <type>/<task> main`
2. Configure commit template: `git config commit.template .gitmessage`
3. Use small, atomic Conventional Commits (`feat`, `fix`, `security`, `docs`, `refactor`, `test`, `chore`) with scopes (`core`, `tauri`, `ui`, `typst`, `security`, `ci`, `docs`).
4. Keep `docs/specs.md`, `docs/architecture.md`, `docs/threat_model.md`, `docs/adr/`, pruned `docs/task_on_hand.md`, and `docs/development_log.md` (append-only, `<= 3` lines/entry) synchronized.

## 3. Mandatory 3-Layer Verification Gate

1. **Layer 1:** `./scripts/verify.sh` (Linux/WSL2) or `pwsh -File ./scripts/verify.ps1` (PowerShell 7+) exits `0` (covering Rust fmt/clippy/test/deny, Frontend typecheck/lint/license check, and Tauri capability/CSP checks once introduced in M0+).
2. **Layer 2:** Fresh-context audit via `.agents/agents/auditor/agent.md` reports `0` Blockers (spec, ADR, threat model, Tauri/Typst isolation, and `GPL-3.0-or-later` compatibility).
3. **Layer 3:** PR presents changed files, L1 evidence, L2 verdict, and rollback notes for human approval.
4. Remove merged worktrees (`worktree.sh remove <task>` / `worktree.ps1 remove <task>`).

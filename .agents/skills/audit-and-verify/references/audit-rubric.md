# Layer-2 Audit Rubric (Reference)

Audit changes strictly in priority order: `Security > Performance > Usability`.

## 1. Security, Secrets, Isolation & Licensing (Blocker)

- Plaintext credentials, tokens, private keys, internal URLs, or real `.env` files?
- Missing canonicalized project-root path checks in `typst-editor-core` (traversal, symlink escape)?
- Unbounded compile/render memory, recursion, font-size, or package extraction?
- Over-broad Tauri v2 capabilities (`fs:allow-all`, unrestricted `shell:allow-open`) or weak/missing CSP (`null`, `unsafe-eval`, external origins)?
- Inline SVG preview DOM rendering risking XSS instead of PNG/Pixmap protocol transport?
- Outbound network call or telemetry violating offline-first / Network-Default-Deny?
- Unpinned `:latest` tags, floating `main`/`master` refs, or invented unverified version numbers (must be verified or `[PIN_REQUIRED]`)?
- Any dependency, copied snippet, or asset incompatible with `GPL-3.0-or-later` (`GPL-2.0-only`, SSPL, Source-Available, Non-Commercial, proprietary, unlicensed), or missing Apache-2.0 `NOTICE` preservation?

## 2. Spec, ADR & Brand Compliance (Blocker)

- Every acceptance criterion in `docs/specs.md` and active PRP met?
- Any violation of `docs/adr/` decisions without a superseding ADR, or Tauri/DOM imports inside `typst-editor-core`?
- Any Typst Brand Guidelines conflict in naming, logos, or endorsement wording?

## 3. Correctness & Performance (Blocker or Warning)

- Logic bugs, unhandled errors, race conditions, UI-thread-blocking compiles, or cross-OS breakage (Windows/macOS/Linux, WSL2 vs. PowerShell 7+)?

## 4. Hygiene & Docs Sync (Warning or Note)

- Missing 3-line SPDX header (`#` scripts, `//` Rust/TS/JS)?
- Drift in `docs/specs.md`, `docs/architecture.md`, `docs/threat_model.md`, `docs/roadmap.md`, `docs/task_on_hand.md`, or `docs/development_log.md` (`<= 3` lines/entry)?

## Severities

- **Blocker:** Security/secret/sandbox/license/brand conflict, spec/ADR break, broken core logic, or failed L1. Merge forbidden.
- **Warning:** Edge-case risk, missing corner-case test, perf weakness, or doc drift. Fix or justify.
- **Note:** Optional clarity or polish improvement.

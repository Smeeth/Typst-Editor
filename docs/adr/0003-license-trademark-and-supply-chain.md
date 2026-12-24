# ADR-0003: License, Brand Guidelines & Supply-Chain Governance

- **Status:** `Accepted`
- **Date:** `2026-12-24`
- **Owners:** Lead System Architect / Maintainer
- **Refs:** `docs/specs.md` (`SEC-002`, `SEC-003`), `docs/threat_model.md` (`T-06`)

## 1. Context

The project must remain Free and Open-Source under **`GNU GPL-3.0-or-later`** with verifiable compliance across every direct and transitive Cargo and npm dependency, clean attribution for permissive dependencies (including Apache-2.0 `NOTICE` files), full respect for **Typst Brand Guidelines**, and explicit awareness of downstream distribution restrictions (particularly Apple App Store rules for potential future iOS/iPadOS builds).

## 2. Decision

1. **Project License:** License the entire repository and original source code under **`GNU GPL-3.0-or-later`** (canonical FSF text in `LICENSE`, SHA-256 `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`, 3-line SPDX headers on every source/script file).
2. **Strict GPLv3+-Compatible Allowlist:** Enforce via **`cargo-deny`** (`deny.toml` in M0, tool pin `[PIN_REQUIRED]`) and an automated **JS lockfile license check** (`check:licenses` in M0, tool pin `[PIN_REQUIRED]`).
   - **Allowed (representative):** `GPL-3.0-or-later`, `MIT`, `Apache-2.0`, `Apache-2.0 WITH LLVM-exception`, `BSD-2-Clause`, `BSD-3-Clause`, `ISC`, `Zlib`, `Unicode-3.0`, `CC0-1.0`, `MPL-2.0` (file-level copyleft, compatible with GPLv3+).
   - **Explicitly Forbidden (CI Blocker):** `GPL-2.0-only`, `SSPL-1.0`, Source-Available (Business Source License `BUSL-1.1`/Elastic/PolyForm — distinct from GPLv3+-compatible Boost Software License `BSL-1.0`), Non-Commercial (`CC-BY-NC-*`), proprietary/unlicensed code.
3. **Apache-2.0 `NOTICE` & OFL Font Attribution:** Preserve all required upstream `NOTICE` files (e.g., `typst` crate family and optional `tinymist`, both Apache-2.0) and bundled M2 **OFL fallback font** licenses in `THIRD_PARTY_NOTICES.md` and inside release bundles/About dialog (satisfying GPLv3 Section 5(d) "Appropriate Legal Notices").
4. **Reproducible Supply Chain:** Commit `Cargo.lock` and `pnpm-lock.yaml`; enforce `cargo --locked` and `pnpm install --frozen-lockfile --ignore-scripts`; pin CI actions by 40-char SHA and OCI images by `@sha256` digest; manage updates via `renovate.json`.
5. **Typst Brand Guidelines:** Use the independent working brand name **Satzwerk** (*"Independent Offline Editor for Typst"*) and original icons; state explicitly in `README.md`, docs, and UI About dialog that the project is unofficial and not affiliated with or endorsed by Typst GmbH.
6. **Future iOS / iPadOS App Store Implication:** Document explicitly that **Apple App Store DRM and Terms of Service conflict with GPLv3 Section 6 (User Products / anti-Tivoization) and Section 10 (no further restrictions)**. Any future iOS/iPadOS App Store distribution requires a separate legal/licensing decision beforehand (e.g., AltStore/EU alternative distribution, sideloading, CLA + dual-licensing, or non-GPLv3 redistribution strategy). Direct GPLv3 App Store uploads are **forbidden** without prior legal resolution.

## 3. Rejected Alternatives

- **Permissive-only (`MIT` / `Apache-2.0`) project license:** Conflicts with the Maintainer's binding `GPL-3.0-or-later` requirement.
- **Manual spreadsheet-only license tracking:** Prone to silent drift through transitive Cargo/npm updates; automated `cargo-deny` + JS license checks prevent regressions before merge.
- **Using "Typst" as brand/logo implying official status:** Violates Typst Brand Guidelines and trademark expectations.
- **Deferring Apple App Store GPLv3 analysis until iOS port starts:** Risks investing in an unpublishable distribution channel or forcing rushed relicensing without contributor CLAs.

## 4. Consequences

- **Security:** Automated lockfile, advisory, and SHA-pin gates reduce supply-chain tampering (`T-06`).
- **Performance:** Negligible runtime impact; adds seconds to CI verification.
- **Usability:** Clear legal compliance, transparent notices, and zero surprise licensing blockers for desktop users and contributors.
- **Trade-Offs:** Slightly stricter dependency curation; any dependency with unusual/dual license expressions requires explicit review before adding to `deny.toml`; iOS App Store distribution remains legally gated until resolved.

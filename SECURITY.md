# Security Policy (`SECURITY.md`)

Security holds top priority: **`Security > Performance > Usability`**.

See [docs/threat_model.md](./docs/threat_model.md) and [docs/adr/0004-security-permissions-and-isolation.md](./docs/adr/0004-security-permissions-and-isolation.md) for the full threat model and security architecture.

## 1. Reporting Vulnerabilities

> **`[ATTACH_REPO_URL_BEFORE_PUBLISH]`** Enable Private Vulnerability Reporting on both Codeberg and GitHub when remotes are attached before the first public release.

Do **not** open public issues or PRs for suspected vulnerabilities.

- **Private Channel:** **GitHub & Codeberg Private Vulnerability Reporting** (`[ATTACH_REPO_URL_BEFORE_PUBLISH]`)
- **Include:** Affected component (`typst-editor-core` / `src-tauri` / `frontend` / CI), minimal reproduction (no live secrets/PII), impact estimate, and optional fix.
- **Target Response:** Initial acknowledgement within 72 hours; coordinated fix and disclosure based on severity.

## 2. Enforced Security Controls

- **Untrusted Document Isolation:** `.typ` sources, relative imports, images, and package archives are treated as untrusted and confined to canonicalized project/cache roots (`SEC-004`).
- **Tauri v2 Least-Privilege & Zero Telemetry:** Minimal capabilities, strict CSP (no `unsafe-eval` or external origins), PNG/Pixmap preview transport (preventing inline SVG XSS), and strict Network-Default-Deny (`SEC-005`).
- **Zero Secrets:** Enforced by `.gitignore`, `.aiignore`, `.gitleaks.toml`, `.pre-commit-config.yaml`, dual-forge CI scans, and `scripts/verify.*` (`SEC-001`).
- **Supply-Chain & License Gate:** Pinned lockfiles (`Cargo.lock`, `pnpm-lock.yaml`), immutable SHA/digest CI pins, `cargo-deny` + JS license checks blocking non-GPLv3+ licenses (`SEC-002`, `SEC-003`).

## 3. Supported Versions

| Branch / Version | Security Support |
| :--- | :--- |
| `main` (pre-M0 foundation) | Active |
| Older commits | Unsupported |

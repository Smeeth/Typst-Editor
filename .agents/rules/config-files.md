---
trigger: glob
globs: "**/*.yaml, **/*.yml, **/*.json, **/*.toml, **/Cargo.lock, **/pnpm-lock.yaml, **/tauri.conf.json, **/capabilities/*.json, **/deny.toml"
description: Enforces formatting, SHA/digest pinning, Tauri least-privilege capabilities/CSP, and lockfile hygiene.
---

# Config, Capability & Lockfile Hygiene

1. **Format:** Prefer `.yaml` over `.yml`. Use UTF-8, LF, 2-space indent, zero tabs. Keep JSON strictly RFC-8259 compliant.
2. **Deterministic Pinning:** Never use `:latest`, `-latest`, or floating `main`/`master` refs in CI actions, containers, or pre-commit hooks. Pin immutable commit SHAs, `@sha256` digests, and exact versions in `Cargo.lock` / `pnpm-lock.yaml`.
3. **Tauri Least-Privilege:** Keep `src-tauri/tauri.conf.json` CSP explicit and strict (no `null`, no `unsafe-eval`, no external origins). Grant only scoped permissions in `src-tauri/capabilities/*.json` (never wildcard `fs:allow-all` or unrestricted `shell:allow-open`).
4. **Security Defaults & Validation:** Zero plaintext secrets in config files. CI workflows must set `permissions: contents: read`. Pass `scripts/verify.*` before committing.

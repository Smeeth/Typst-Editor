---
trigger: always_on
description: Enforces zero-secret hygiene, .typ/IPC Zero-Trust, Tauri CSP/capabilities, SPDX headers, and GPL-3.0-or-later gate.
---

# Security, Secrets & License Hygiene

1. **Zero Secrets & Telemetry:** Never commit/log secrets or real `.env` files. Offline-first; zero telemetry; network default-deny.
2. **Zero-Trust (`.typ` & IPC):** Canonicalize paths inside project root (block traversal/symlinks); enforce minimal Tauri v2 capabilities & strict CSP (no `unsafe-eval`, no external origins).
3. **No Destructive Ops:** Never run `rm -rf`, `git reset --hard`, `git clean -fd`, or `git push --force`; `.agents/hooks.json` enforces `scripts/agent-guard.py`.
4. **3-Line SPDX Header:** Start source/script files with relative path, purpose, and `SPDX-License-Identifier: GPL-3.0-or-later` (`#` scripts, `//` Rust/TS/JS).
5. **License Gate (`GPL-3.0-or-later`):** Forbid `GPL-2.0-only`, SSPL, Source-Available, Non-Commercial, and unlicensed deps/assets; preserve Apache-2.0 `NOTICE` files.

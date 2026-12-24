# ADR-0004: Security, Tauri v2 Permissions, CSP & Document Isolation

- **Status:** `Accepted`
- **Date:** `2026-12-24`
- **Owners:** Lead System Architect / Maintainer
- **Refs:** `docs/specs.md` (`SEC-004`, `SEC-005`), `docs/threat_model.md` (`T-01`–`T-07`)

## 1. Context

A Typst editor opens arbitrary, potentially untrusted `.typ` projects containing `#import`, `#include`, `#image`, `#read`, `#csv`, `#json`, `#bibliography`, custom fonts, and packages. Inside a Tauri v2 desktop app, any failure in filesystem confinement, preview rendering, or WebView IPC capability scoping could escalate from a crafted document to local credential theft or arbitrary code execution.

## 2. Decision

1. **Tauri v2 Least-Privilege Capabilities:** Maintain explicit, minimal per-window permissions under `src-tauri/capabilities/*.json`. Forbid `fs:allow-all`, unrestricted `shell:allow-open`, `http:allow-all`, and updater plugins. Enforce baseline checks automatically in `scripts/verify.*`.
2. **Strict Content Security Policy (CSP):** Define an explicit non-null `app.security.csp` in `src-tauri/tauri.conf.json` with `default-src 'self'`, `style-src 'self'` (CodeMirror mounted in `ShadowRoot` using `adoptedStyleSheets`), zero `unsafe-eval`, zero `unsafe-inline` scripts, `frame-ancestors 'none'`, and zero external HTTP(S)/WS origins (allowing only `img-src 'self' blob:` for rendered preview tiles).
3. **Canonicalized Filesystem Jail (`vfs.rs`):** Every `typst::World` filesystem read passes through a single canonicalized resolver confined to the opened project root (and validated read-only font/package cache dirs). Reject `..` escapes, absolute paths, Windows drive/UNC/device paths, NUL bytes, and symlinks resolving outside allowed roots. Never pass raw arbitrary filesystem paths from JS IPC commands without backend authorization / native OS dialog approval.
4. **Safe Preview Transport (Binary `tauri::ipc::Response` PNG → `Blob` URLs):** Return rasterized PNG bytes over binary Tauri IPC accepting strictly numeric parameters `(generation, page_index, dpi)` backed solely by the in-memory worker cache — converted to WebView `Blob` URLs with explicit `URL.revokeObjectURL` cleanup. This supersedes the original `typst-preview://` custom-protocol sketch for M1 to maintain strict WebView2 CSP compatibility while keeping zero Base64 overhead and zero untrusted inline SVG markup in the DOM.
5. **Network-Default-Deny & Zero Telemetry:** No outbound HTTP/WS requests, no analytics, and no automatic `@preview` downloads during compile/open. Any future network feature (e.g., opt-in `@preview` package fetch) requires a dedicated ADR/spec update and explicit per-action user consent.

## 3. Rejected Alternatives

- **Disabling CSP (`csp: null`) or enabling `fs:allow-all` for convenience:** Allows any XSS flaw or malicious dependency to exfiltrate arbitrary host files (`SEC-005` Blocker).
- **Rendering live preview as inline `<svg>` in the WebView DOM:** Exposes the editor UI to SVG/CSS/foreignObject injection gadgets from untrusted `.typ` documents or embedded SVGs (`T-04`).
- **Passing Base64-encoded images over JSON IPC:** High serialization/memory overhead on HiDPI multi-page documents; binary Tauri IPC `Response` streaming is faster and cleaner.
- **Background auto-downloading `@preview` packages on open:** Leaks user IP/document metadata and silently executes untrusted remote Typst code/packages (`T-03`, `T-07`).

## 4. Consequences

- **Security:** Defense-in-depth across document VFS, worker isolation, preview protocol, CSP, capabilities, and network denial.
- **Performance:** Binary IPC PNG transfer avoids JSON/Base64 bloat and keeps scrolling responsive; compile watchdog and pixel/tile limits bound DoS impact.
- **Usability:** Safe opening of unknown `.typ` documents by default; users receive clear, actionable errors when a document tries to read outside the project root or references an uncached `@preview` package.
- **Trade-Offs:** Users must place shared assets inside the project root (or open the parent folder) and ensure `@preview` packages are cached offline (strict offline-only default in M1/M2; any future opt-in download requires a dedicated ADR).

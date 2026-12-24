# Threat Model & Security Concept (`docs/threat_model.md`)

> **Status:** Pre-M0 Security Architecture (living document — update whenever new IPC commands, capabilities, parsers, or external integrations are added).
> **Priority Hierarchy:** `Security > Performance > Usability`.
> **Related:** [docs/specs.md](./specs.md) (`SEC-001`–`SEC-005`) | [ADR-0003](./adr/0003-license-trademark-and-supply-chain.md) | [ADR-0004](./adr/0004-security-permissions-and-isolation.md).

## 1. Protected Assets

1. **User filesystem outside the opened project root** (SSH keys, `.env`, browser profiles, OS credentials, unrelated documents).
2. **User documents inside the project root** (integrity, confidentiality — zero unintended exfiltration or corruption).
3. **Host OS integrity & WebView process boundary** (preventing arbitrary command execution or privilege escalation from document/IPC input).
4. **Software supply chain & license compliance** (reproducible builds, verified `GPL-3.0-or-later` graph, no compromised dependencies or CI actions).
5. **User privacy** (strict offline-first, zero telemetry).

## 2. Trust Boundaries

| Boundary | Untrusted Side | Trusted Side | Enforcement Gate |
| :--- | :--- | :--- | :--- |
| **TB-1: Document Input** | `.typ` files, `#import`/`#include`, `#image`, `#read`, `#csv`, `#json`, `#bibliography`, project fonts | `crates/typst-editor-core` | `vfs.rs` canonicalized jail, `limits.rs`, `fonts.rs` size caps |
| **TB-2: Package Input** | `@local` / `@preview` package archives & manifests | `packages.rs` | Offline-default-deny, safe archive extraction, size/entry caps |
| **TB-3: WebView ↔ Rust** | WebView DOM/JS state, IPC command args, custom protocol URLs | `src-tauri` command handlers | Typed DTO validation, scoped capabilities, strict CSP, `typst-preview://` PNG tiles |
| **TB-4: Host ↔ Subprocess** | Optional Tinymist LSP (M3, Desktop only) | `lsp_bridge.rs` | Opt-in, explicit binary path/hash, root-scoped workspace, timeout/crash isolation |
| **TB-5: Build / Supply Chain** | Cargo crates, npm packages, fonts, CI actions, container images | Repo & release artifacts | Committed lockfiles, `--ignore-scripts`, `cargo-deny`, JS license audit, SHA/digest CI pins |

## 3. Threat Scenarios & Technical Mitigations

### T-01: Malicious `.typ` Documents (DoS, Resource Exhaustion, WASM Plugins)

- **Likelihood / Impact:** Medium / High (opening a shared academic/internet `.typ` file).
- **Attack Vectors:**
  - Infinite macro/function recursion, exponential layout blowup, or giant generated grids/images causing CPU hang or OOM kill.
  - Malicious Typst WASM plugin (`plugin("evil.wasm")`) attempting excessive memory/CPU use.
  - Pathological font shaping or huge embedded raster images.
- **Mitigations:**
  - Dedicated background compile/render worker thread (UI remains responsive and user can cancel/close document).
  - Enforce explicit limits in `limits.rs` (compile timeout/watchdog, max page count warning/cap, max input/asset file size, bounded tile DPI & pixel dimensions, bounded `comemo` cache size).
  - Evaluate Typst WASM plugin execution policy in M1/M2 (default-deny or explicit per-project trust prompt before executing `.wasm` plugins).
- **Verification:** Core unit/integration tests with synthetic bomb inputs (deep recursion, oversized asset, huge image dimensions) asserting clean structured error and bounded memory/time.

### T-02: Path Traversal & Symlink Escapes (Imports, Includes, Assets)

- **Likelihood / Impact:** High / Critical (classic document-compiler vulnerability).
- **Attack Vectors:**
  - `#read("../../../../etc/passwd")`, `#image("C:\\Users\\victim\\.ssh\\id_rsa")`, `#import("/abs/path/secret.typ")`.
  - Symlinks, NTFS junctions, or reparse points inside a project folder pointing outside the project root.
  - Windows-specific tricks: `\\?\` extended prefixes, UNC paths (`\\server\share`), reserved device names (`CON`, `NUL`), mixed `/` and `\`, case-insensitive collisions, NUL bytes.
- **Mitigations:**
  - Single canonicalized `vfs.rs` gateway used by **every** `typst::World` filesystem read.
  - Reject absolute paths, drive-letter prefixes, UNC/device paths, `..` escaping virtual root, and NUL bytes *before* touching disk.
  - Resolve real OS path via `canonicalize()` (or platform-equivalent symlink-following check) and verify `resolved.starts_with(canonical_project_root)` strictly; deny symlinks pointing outside the project root.
  - Apply identical root checks to `typst-preview://` paths, workspace tree listing, and M3 Tinymist root configuration.
- **Verification:** Automated cross-OS path-traversal test suite in `typst-editor-core` covering `..`, absolute paths, Windows prefixes/UNC, NUL bytes, and real symlink-escape fixtures.

### T-03: Malicious or Tampered Typst Packages (`@preview` / `@local`)

- **Likelihood / Impact:** Medium / High.
- **Attack Vectors:**
  - Silent auto-download of untrusted packages from remote registry exposing IP/document metadata or pulling compromised code.
  - Zip-slip / tar-slip (`../`) or decompression bombs during offline archive import.
  - Symlink/hardlink entries inside package archives escaping cache dir.
- **Mitigations:**
  - **Offline-first, Network-Default-Deny:** `@preview` never downloads automatically in the background; only pre-cached local packages or explicitly user-approved imports resolve.
  - Archive validator enforces: relative normalized paths only, no `..`, no symlinks/hardlinks/device nodes, strict max file count, max single-file size, and max total uncompressed bytes.
  - If a future opt-in download feature is added via a dedicated ADR, verify checksums where available, use Rust TLS without disabling cert validation, and cache read-only outside the user's project root.
- **Verification:** Archive-import unit tests for zip-slip, symlinks, oversize decompression, and invalid manifest fields; network-denial tests ensuring zero sockets open during compilation.

### T-04: WebView XSS, SVG Injection & Tauri IPC Privilege Escalation

- **Likelihood / Impact:** Medium / Critical.
- **Attack Vectors:**
  - Malicious `.typ` filename, diagnostic string, outline heading, or package name rendered via `innerHTML` executing JS inside the WebView.
  - Rendering Typst preview output as inline SVG in the WebView DOM allowing script/style/foreignObject injection.
  - Compromised JS context abusing overly broad Tauri capabilities (`fs:allow-all`, `shell:allow-open`) to read/write arbitrary files or spawn binaries.
  - Crafted `typst-preview://` request reading arbitrary local files.
- **Mitigations:**
  - **Strict CSP** (`src-tauri/tauri.conf.json`): `default-src 'self'`, `img-src 'self' typst-preview: blob: data:`, zero `unsafe-eval`, zero `unsafe-inline` scripts, zero external origins (exact header verified in M0).
  - **PNG/Pixmap preview tiles** via scoped `typst-preview://tile/<generation>/<page>/<dpi>` (strictly numeric parameters mapped to in-memory rendered tiles, **never** file paths and **never** inline SVG in DOM).
  - **Safe DOM rendering:** strictly `textContent` / framework auto-escaping for filenames, diagnostics, and labels; never `innerHTML` with untrusted strings.
  - **Minimal Tauri v2 capabilities:** explicit per-window permissions only; no `fs:allow-all`, no `shell:allow-open`, no `http:allow-all` (automatically enforced by `scripts/verify.*`).
  - **Backend-enforced authorization:** Tauri commands accept only project-relative paths or opaque handles authorized via native OS dialogs — never arbitrary absolute paths from JS.
- **Verification:** `scripts/verify.*` CSP/capability check + self-tests, L2 `auditor` IPC review, negative tests for malformed `typst-preview://` URLs and XSS-payload filenames.

### T-05: Malformed Font Files & Parser DoS

- **Likelihood / Impact:** Low–Medium / Medium.
- **Attack Vectors:** Corrupt or crafted `.ttf`/`.otf` file inside a project font directory triggering parser crash, panic, or excessive memory allocation.
- **Mitigations:**
  - Lazy metadata scan with strict max font file size and max font count per project directory.
  - Catch errors gracefully without aborting the app (skip invalid font with structured diagnostic warning).
  - Keep font-parsing Rust crates (`ttf-parser`, `rustybuzz` via `typst`) patched through `cargo-deny` advisory checks and Renovate.
- **Verification:** Tests covering corrupt/truncated font bytes and oversized font rejection.

### T-06: Supply-Chain Compromise (Cargo, npm/pnpm, CI Actions, License Drift)

- **Likelihood / Impact:** Medium / Critical.
- **Attack Vectors:**
  - Malicious npm `postinstall` script executing arbitrary code on dev/CI machines.
  - Typosquatted or hijacked Cargo/npm package or mutable CI action tag (`@main`, `:latest`).
  - Transitive dependency introducing `GPL-2.0-only`, SSPL, Source-Available, or Non-Commercial terms.
- **Mitigations:**
  - Committed `Cargo.lock` and `pnpm-lock.yaml`; CI installs use `cargo --locked` and `pnpm install --frozen-lockfile --ignore-scripts`.
  - `cargo-deny` (`deny.toml` in M0) checks Rust advisories, bans duplicate/untrusted sources, and enforces the strict GPLv3+ license allowlist.
  - JS lockfile license check script (`check:licenses` in M0) enforces equivalent GPLv3+ allowlist on all direct and transitive frontend packages.
  - Dual-forge CI workflows pin all actions by 40-char commit SHA, OCI images by `@sha256` digest, and set `permissions: contents: read`.
  - Pre-commit hooks pinned by 40-char SHA; `renovate.json` manages reviewed pin updates.
- **Verification:** `scripts/verify.*`, `cargo deny check`, `check:licenses`, Gitleaks OCI scan, L2 `auditor` diff check on every new dependency.

### T-07: Accidental Telemetry or Outbound Network Leakage

- **Likelihood / Impact:** Low / High (violates core product guarantee).
- **Attack Vectors:** Dependency phone-home, Tauri updater plugin enabled by default, remote webfont/CDN URL in frontend HTML/CSS, or external `<img src="https://...">`.
- **Mitigations:**
  - No telemetry, analytics, crash-reporting, or updater crates/plugins.
  - CSP blocks all external HTTP(S)/WS connections in the WebView.
  - All editor fonts/assets are bundled locally inside `frontend/`; zero CDN references.
  - Documented zero-network policy verified in L2 reviews and M1/M3 smoke tests.
- **Verification:** Grep/CSP audit confirming no external URLs or `http`/updater plugins; manual/automated offline launch test (network disabled).

## 4. Residual Risks & Non-Covered Threats

- **Compromised local OS / malware:** Out of scope for an application-level desktop sandbox.
- **Zero-day vulnerabilities in OS WebView (WebView2 / WKWebView / WebKitGTK):** Mitigated by relying on OS-maintained system WebViews (no stale bundled Chromium) plus strict CSP and PNG-tile preview isolation.
- **Optional Tinymist LSP subprocess (M3):** Runs with user privileges outside WebView; mitigated by making it opt-in, Desktop-only, root-scoped, and replaceable by the pure-Rust core fallback.

// crates/typst-editor-core/src/lib.rs
// Public facade for the UI-independent Satzwerk Typst editor core crate.
// SPDX-License-Identifier: GPL-3.0-or-later

pub mod diagnostics;
pub mod fonts;
pub mod limits;
pub mod overlay;
pub mod render;
pub mod vfs;
pub mod worker;
pub mod world;

use serde::{Deserialize, Serialize};
use thiserror::Error;

pub use diagnostics::{DiagnosticItem, DiagnosticSeverity, DiagnosticSpan};
pub use limits::ResourceLimits;
pub use overlay::BufferOverlay;
pub use render::{render_page_png, CompileSnapshot, PageMeta};
pub use vfs::{normalize_relative_path, ProjectRoot};
pub use worker::{compile_in_memory, spawn_compile_worker, CompileJob, WorkerHandle};

/// Default offline sample document loaded when creating a new file in Satzwerk.
pub const STARTER_TYPST_DOCUMENT: &str = r#"#set page(paper: "a4", margin: 2.2cm)
#set text(size: 11pt, lang: "de")

= Willkommen bei Satzwerk

Dies ist ein *lokales, offline-fähiges* Typst-Dokument in **Satzwerk** (Tauri v2 + entkoppeltes `typst-editor-core`).

== Schnelltest

- Bearbeite diesen Text links im *CodeMirror 6*-Editor.
- Die Live-Vorschau rechts wird asynchron als PNG gerendert.
- Fehler erscheinen inline sowie in der Leiste unten und sind klickbar.

== Mathematik

$ sum_(k=1)^n k = (n (n + 1)) / 2 $

#table(
  columns: (auto, 1fr),
  inset: 6pt,
  [*Eigenschaft*], [*Status*],
  [Offline-First], [Aktiv — keine Telemetrie],
  [Lizenz], [GNU GPL-3.0-or-later],
  [VFS-Isolation], [Projekt-Root-Jail aktiv],
)
"#;

/// Static capability and runtime identity snapshot exposed to host shells (Desktop / Mobile / WASM).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CoreStatus {
    /// Human-readable application name complying with Typst Brand Guidelines.
    pub app_name: String,
    /// Domain crate identifier.
    pub core_crate: String,
    /// Crate package version from Cargo metadata.
    pub core_version: String,
    /// Project SPDX license identifier.
    pub license: String,
    /// Whether outbound network requests are disabled by default.
    pub offline_only: bool,
    /// Whether telemetry/analytics are compiled in or active.
    pub telemetry_enabled: bool,
}

/// Errors produced by `typst-editor-core` security, VFS, and rendering boundaries.
#[derive(Debug, Error, Clone, PartialEq, Eq)]
pub enum CoreError {
    /// Supplied virtual path was empty after trimming separators.
    #[error("path must not be empty")]
    EmptyPath,
    /// Supplied virtual path contained an interior NUL byte.
    #[error("path must not contain NUL bytes")]
    ContainsNul,
    /// Supplied virtual path attempted to escape the project root or reference an absolute/UNC location.
    #[error("path escapes project root or uses forbidden prefix: {0}")]
    ForbiddenPath(String),
    /// Requested virtual file or preview page was not found.
    #[error("not found: {0}")]
    NotFound(String),
    /// Request exceeded configured resource bounds.
    #[error("resource limit exceeded: {0}")]
    ResourceLimit(String),
    /// Underlying filesystem or worker I/O failure.
    #[error("I/O error: {0}")]
    Io(String),
    /// Compilation or rasterization failure.
    #[error("render error: {0}")]
    Render(String),
}

/// Returns the immutable baseline status snapshot for the domain core.
pub fn core_status() -> CoreStatus {
    CoreStatus {
        app_name: "Satzwerk".to_string(),
        core_crate: env!("CARGO_PKG_NAME").to_string(),
        core_version: env!("CARGO_PKG_VERSION").to_string(),
        license: "GPL-3.0-or-later".to_string(),
        offline_only: true,
        telemetry_enabled: false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn status_enforces_offline_zero_telemetry_gpl() {
        let status = core_status();
        assert_eq!(status.app_name, "Satzwerk");
        assert_eq!(status.core_crate, "typst-editor-core");
        assert_eq!(status.license, "GPL-3.0-or-later");
        assert!(status.offline_only);
        assert!(!status.telemetry_enabled);
    }

    #[test]
    fn normalizes_valid_relative_paths() {
        assert_eq!(
            normalize_relative_path("chapters/intro.typ"),
            Ok("chapters/intro.typ".to_string())
        );
        assert_eq!(
            normalize_relative_path(r"assets\.\fig.png"),
            Ok("assets/fig.png".to_string())
        );
    }

    #[test]
    fn rejects_traversal_absolute_unc_drive_nul_and_devices() {
        let cases = [
            "",
            "   ",
            ".",
            "../secret.typ",
            "chapters/../../secret.typ",
            "/etc/passwd",
            r"\Windows\System32",
            r"\\server\share\file.typ",
            r"\\?\C:\secret.typ",
            "C:/Users/victim/id_rsa",
            "d:relative.typ",
            "bad\0path.typ",
            "CON",
            "CON .txt",
            "sub/CON /file.typ",
            "sub/NUL .typ",
            "CONIN$",
            "sub/conout$.typ",
            "sub/.. /secret.typ",
            "sub/file.typ.",
            "sub /file.typ",
            "sub/file.typ:stream",
            "sub/nul.txt",
            "sub/bad\x07.typ",
        ];
        for bad in cases {
            assert!(
                normalize_relative_path(bad).is_err(),
                "expected rejection for {bad:?}"
            );
        }
    }
}

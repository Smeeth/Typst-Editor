// crates/typst-editor-core/src/lib.rs
// Public facade for the UI-independent Satzwerk Typst editor core crate.
// SPDX-License-Identifier: GPL-3.0-or-later

use serde::{Deserialize, Serialize};
use thiserror::Error;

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

/// Errors produced by `typst-editor-core` security and path-validation boundaries.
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

/// Normalizes and validates a project-relative virtual path prior to filesystem access (SEC-004 seed).
///
/// Rejects NUL bytes, leading slashes, Windows drive/extended/UNC prefixes, reserved device names,
/// and parent-directory (`..`) traversal components. Full OS canonicalization and symlink checks
/// are layered on top in `M1-WP1` (`vfs.rs`).
pub fn normalize_relative_path(raw: &str) -> Result<String, CoreError> {
    if raw.contains('\0') {
        return Err(CoreError::ContainsNul);
    }

    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err(CoreError::EmptyPath);
    }

    if trimmed.starts_with('/') || trimmed.starts_with('\\') {
        return Err(CoreError::ForbiddenPath(trimmed.to_string()));
    }

    // Reject Windows drive prefixes (e.g., `C:...`) and extended-length prefixes.
    let bytes = trimmed.as_bytes();
    if bytes.len() >= 2 && bytes[0].is_ascii_alphabetic() && bytes[1] == b':' {
        return Err(CoreError::ForbiddenPath(trimmed.to_string()));
    }

    let mut segments: Vec<&str> = Vec::new();
    for part in trimmed.split(['/', '\\']) {
        if part.is_empty() || part == "." {
            continue;
        }
        // Reject NTFS Alternate Data Streams / colons, control chars, and trailing dots/spaces.
        if part.contains(':')
            || part.chars().any(char::is_control)
            || part.ends_with(' ')
            || part.ends_with('.')
        {
            return Err(CoreError::ForbiddenPath(trimmed.to_string()));
        }
        let seg_trimmed = part.trim();
        if seg_trimmed.is_empty() || seg_trimmed == ".." {
            return Err(CoreError::ForbiddenPath(trimmed.to_string()));
        }
        if is_windows_reserved_device_name(seg_trimmed) {
            return Err(CoreError::ForbiddenPath(trimmed.to_string()));
        }
        segments.push(part);
    }

    if segments.is_empty() {
        return Err(CoreError::EmptyPath);
    }

    Ok(segments.join("/"))
}

fn is_windows_reserved_device_name(segment: &str) -> bool {
    let stem = segment.split('.').next().unwrap_or(segment).trim_end();
    let upper = stem.to_ascii_uppercase();
    matches!(
        upper.as_str(),
        "CON"
            | "CONIN$"
            | "CONOUT$"
            | "PRN"
            | "AUX"
            | "NUL"
            | "COM1"
            | "COM2"
            | "COM3"
            | "COM4"
            | "COM5"
            | "COM6"
            | "COM7"
            | "COM8"
            | "COM9"
            | "LPT1"
            | "LPT2"
            | "LPT3"
            | "LPT4"
            | "LPT5"
            | "LPT6"
            | "LPT7"
            | "LPT8"
            | "LPT9"
    )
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

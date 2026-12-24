// crates/typst-editor-core/src/vfs.rs
// Canonicalized project-root VFS jail blocking path traversal and symlink escapes (SEC-004).
// SPDX-License-Identifier: GPL-3.0-or-later

use std::fs;
use std::io::{self, Read};
use std::path::{Path, PathBuf};

use crate::CoreError;

/// Canonicalized directory root confining all document-initiated filesystem reads.
#[derive(Debug, Clone)]
pub struct ProjectRoot {
    canonical_root: PathBuf,
}

impl ProjectRoot {
    /// Opens and canonicalizes an existing directory as the strict project root.
    pub fn from_dir(dir: &Path) -> Result<Self, CoreError> {
        let canonical_root = fs::canonicalize(dir)
            .map_err(|err| CoreError::Io(format!("cannot canonicalize project root: {err}")))?;
        if !canonical_root.is_dir() {
            return Err(CoreError::ForbiddenPath(
                "project root is not a directory".to_string(),
            ));
        }
        Ok(Self { canonical_root })
    }

    /// Returns the canonicalized OS path of the project root.
    pub fn path(&self) -> &Path {
        &self.canonical_root
    }

    /// Validates a relative virtual path and ensures the canonicalized target stays inside root.
    pub fn resolve_existing(&self, raw_rel: &str) -> Result<PathBuf, CoreError> {
        let rel = normalize_relative_path(raw_rel)?;
        let candidate = self
            .canonical_root
            .join(rel.replace('/', std::path::MAIN_SEPARATOR_STR));
        let canonical = fs::canonicalize(&candidate).map_err(|err| {
            if err.kind() == io::ErrorKind::NotFound {
                CoreError::NotFound(rel.clone())
            } else {
                CoreError::Io(err.to_string())
            }
        })?;

        if !canonical.starts_with(&self.canonical_root) {
            return Err(CoreError::ForbiddenPath(raw_rel.to_string()));
        }
        Ok(canonical)
    }

    /// Reads raw file bytes inside the project root subject to `max_bytes` via a single handle.
    pub fn read_bytes(&self, raw_rel: &str, max_bytes: u64) -> Result<Vec<u8>, CoreError> {
        let path = self.resolve_existing(raw_rel)?;
        let file = fs::File::open(&path).map_err(|err| CoreError::Io(err.to_string()))?;
        let meta = file
            .metadata()
            .map_err(|err| CoreError::Io(err.to_string()))?;
        if !meta.is_file() {
            return Err(CoreError::ForbiddenPath(raw_rel.to_string()));
        }
        if meta.len() > max_bytes {
            return Err(CoreError::ResourceLimit(format!(
                "file '{raw_rel}' exceeds limit ({} > {max_bytes} bytes)",
                meta.len()
            )));
        }
        let mut buf = Vec::new();
        file.take(max_bytes.saturating_add(1))
            .read_to_end(&mut buf)
            .map_err(|err| CoreError::Io(err.to_string()))?;
        if buf.len() as u64 > max_bytes {
            return Err(CoreError::ResourceLimit(format!(
                "file '{raw_rel}' grew beyond limit while reading (> {max_bytes} bytes)"
            )));
        }
        Ok(buf)
    }

    /// Reads a UTF-8 text file inside the project root subject to `max_bytes`.
    pub fn read_utf8(&self, raw_rel: &str, max_bytes: u64) -> Result<String, CoreError> {
        let bytes = self.read_bytes(raw_rel, max_bytes)?;
        String::from_utf8(bytes)
            .map_err(|err| CoreError::Io(format!("invalid UTF-8 in '{raw_rel}': {err}")))
    }
}

/// Normalizes and validates a project-relative virtual path prior to filesystem access (SEC-004).
///
/// Rejects NUL bytes, leading slashes, Windows drive/extended/UNC prefixes, NTFS alternate data
/// streams (`:`), control characters, trailing dots/spaces, reserved device names, and `..`.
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

    let bytes = trimmed.as_bytes();
    if bytes.len() >= 2 && bytes[0].is_ascii_alphabetic() && bytes[1] == b':' {
        return Err(CoreError::ForbiddenPath(trimmed.to_string()));
    }

    let mut segments: Vec<&str> = Vec::new();
    for part in trimmed.split(['/', '\\']) {
        if part.is_empty() || part == "." {
            continue;
        }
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

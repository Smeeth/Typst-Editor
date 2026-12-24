// crates/typst-editor-core/src/overlay.rs
// In-memory buffer overlay serving unsaved editor contents to the Typst compiler.
// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::HashMap;

use crate::vfs::normalize_relative_path;
use crate::CoreError;

/// In-memory map of normalized project-relative virtual paths to unsaved UTF-8 text.
#[derive(Debug, Clone, Default)]
pub struct BufferOverlay {
    files: HashMap<String, String>,
}

impl BufferOverlay {
    /// Creates an empty buffer overlay.
    pub fn new() -> Self {
        Self::default()
    }

    /// Inserts or replaces an in-memory buffer under a validated project-relative path.
    pub fn set(&mut self, raw_rel: &str, content: String) -> Result<String, CoreError> {
        let key = normalize_relative_path(raw_rel)?;
        self.files.insert(key.clone(), content);
        Ok(key)
    }

    /// Looks up an unsaved buffer by normalized project-relative path.
    pub fn get(&self, normalized_rel: &str) -> Option<&str> {
        self.files.get(normalized_rel).map(String::as_str)
    }

    /// Removes a specific buffer from the overlay.
    pub fn remove(&mut self, normalized_rel: &str) {
        self.files.remove(normalized_rel);
    }

    /// Clears all in-memory buffers.
    pub fn clear(&mut self) {
        self.files.clear();
    }
}

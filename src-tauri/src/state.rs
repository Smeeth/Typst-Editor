// src-tauri/src/state.rs
// Managed application state wrapping the immutable M0 core status snapshot.
// SPDX-License-Identifier: GPL-3.0-or-later

use typst_editor_core::{core_status, CoreStatus};

/// Read-only application state shared across Tauri IPC commands.
#[derive(Debug, Clone)]
pub struct AppState {
    status: CoreStatus,
}

impl AppState {
    /// Initializes application state directly from `typst-editor-core`.
    pub fn new() -> Self {
        Self {
            status: core_status(),
        }
    }

    /// Returns a cloned snapshot of the current core status.
    pub fn status(&self) -> CoreStatus {
        self.status.clone()
    }
}

impl Default for AppState {
    fn default() -> Self {
        Self::new()
    }
}

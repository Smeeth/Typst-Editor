// src-tauri/src/state.rs
// Managed application state tracking the active Typst document session and compile worker.
// SPDX-License-Identifier: GPL-3.0-or-later

use std::path::PathBuf;
use std::sync::Mutex;

use typst_editor_core::{
    core_status, CompileSnapshot, CoreStatus, ProjectRoot, ResourceLimits, WorkerHandle,
};

/// Mutable session metadata for the currently open `.typ` buffer.
#[derive(Debug)]
pub struct SessionState {
    /// Canonicalized directory root of the active file (None for unsaved scratch buffers).
    pub project_root: Option<ProjectRoot>,
    /// Absolute OS path of the active file on disk (None until saved/opened).
    pub active_file: Option<PathBuf>,
    /// Project-relative virtual entry filename (e.g., `main.typ`).
    pub entry_rel: String,
    /// Monotonically increasing buffer edit generation ID.
    pub generation: u64,
    /// Latest completed compilation snapshot.
    pub latest_snapshot: Option<CompileSnapshot>,
}

impl Default for SessionState {
    fn default() -> Self {
        Self {
            project_root: None,
            active_file: None,
            entry_rel: "main.typ".to_string(),
            generation: 0,
            latest_snapshot: None,
        }
    }
}

/// Shared Tauri-managed state bridging IPC commands to `typst-editor-core`.
#[derive(Debug)]
pub struct AppState {
    status: CoreStatus,
    limits: ResourceLimits,
    session: Mutex<SessionState>,
    worker: Mutex<Option<WorkerHandle>>,
}

impl AppState {
    /// Initializes application state with default resource bounds.
    pub fn new() -> Self {
        Self {
            status: core_status(),
            limits: ResourceLimits::default(),
            session: Mutex::new(SessionState::default()),
            worker: Mutex::new(None),
        }
    }

    /// Registers the background compile worker once Tauri's `AppHandle` is ready.
    pub fn set_worker(&self, handle: WorkerHandle) {
        if let Ok(mut slot) = self.worker.lock() {
            *slot = Some(handle);
        }
    }

    /// Returns a cloned handle to the background compile worker.
    pub fn worker(&self) -> Result<WorkerHandle, String> {
        self.worker
            .lock()
            .map_err(|_| "worker mutex poisoned".to_string())?
            .clone()
            .ok_or_else(|| "compile worker not initialized".to_string())
    }

    /// Returns a cloned snapshot of the static domain-core status.
    pub fn status(&self) -> CoreStatus {
        self.status.clone()
    }

    /// Returns configured resource bounds.
    pub fn limits(&self) -> ResourceLimits {
        self.limits
    }

    /// Accesses the session state mutex.
    pub fn session(&self) -> &Mutex<SessionState> {
        &self.session
    }
}

impl Default for AppState {
    fn default() -> Self {
        Self::new()
    }
}

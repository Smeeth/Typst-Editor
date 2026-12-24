// src-tauri/src/commands.rs
// Typed, validated Tauri v2 IPC commands delegating directly to typst-editor-core.
// SPDX-License-Identifier: GPL-3.0-or-later

use tauri::State;
use typst_editor_core::CoreStatus;

use crate::state::AppState;

/// Returns the static domain-core identity, offline-only, and zero-telemetry snapshot.
#[tauri::command]
pub fn get_app_status(state: State<'_, AppState>) -> CoreStatus {
    state.status()
}

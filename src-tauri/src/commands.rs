// src-tauri/src/commands.rs
// Typed, validated Tauri v2 IPC commands for editing, dialogs, and binary PNG preview.
// SPDX-License-Identifier: GPL-3.0-or-later

use std::fs;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

static SAVE_COUNTER: AtomicU64 = AtomicU64::new(0);

use serde::Serialize;
use tauri::ipc::Response;
use tauri::{AppHandle, State};
use tauri_plugin_dialog::DialogExt;
use typst_editor_core::{
    CompileJob, CompileSnapshot, CoreStatus, ProjectRoot, STARTER_TYPST_DOCUMENT,
};

use crate::state::AppState;

/// Payload returned when creating or opening a `.typ` document.
#[derive(Debug, Clone, Serialize)]
pub struct DocumentPayload {
    pub file_name: String,
    pub display_path: Option<String>,
    pub content: String,
    pub generation: u64,
}

/// Payload returned after saving a `.typ` document to disk.
#[derive(Debug, Clone, Serialize)]
pub struct SaveResult {
    pub file_name: String,
    pub display_path: String,
}

/// Returns the static domain-core identity, offline-only, and zero-telemetry snapshot.
#[tauri::command]
pub fn get_app_status(state: State<'_, AppState>) -> CoreStatus {
    state.status()
}

/// Resets the session to an unsaved starter document and triggers background compilation.
#[tauri::command]
pub fn new_document(state: State<'_, AppState>) -> Result<DocumentPayload, String> {
    let worker = state.worker()?;
    let content = STARTER_TYPST_DOCUMENT.to_string();

    let (generation, entry_rel) = {
        let mut session = state
            .session()
            .lock()
            .map_err(|_| "session mutex poisoned".to_string())?;
        session.project_root = None;
        session.active_file = None;
        session.entry_rel = "main.typ".to_string();
        session.generation = session.generation.saturating_add(1);
        (session.generation, session.entry_rel.clone())
    };

    worker
        .schedule_compile(CompileJob {
            generation,
            project_root: None,
            entry_rel: entry_rel.clone(),
            content: content.clone(),
        })
        .map_err(|err| err.to_string())?;

    Ok(DocumentPayload {
        file_name: entry_rel,
        display_path: None,
        content,
        generation,
    })
}

/// Opens a native file dialog to pick a local `.typ` file and confines VFS to its parent folder.
#[tauri::command]
pub async fn open_document(
    app: AppHandle,
    state: State<'_, AppState>,
) -> Result<Option<DocumentPayload>, String> {
    let dialog_app = app.clone();
    let picked = tauri::async_runtime::spawn_blocking(move || {
        dialog_app
            .dialog()
            .file()
            .add_filter("Typst Document", &["typ"])
            .blocking_pick_file()
    })
    .await
    .map_err(|err| format!("open dialog task failed: {err}"))?;

    let Some(file_path) = picked else {
        return Ok(None);
    };

    let os_path = file_path
        .into_path()
        .map_err(|err| format!("selected path is not a local file: {err}"))?;
    let canonical = fs::canonicalize(&os_path)
        .map_err(|err| format!("cannot canonicalize selected file: {err}"))?;

    let max_bytes = state.limits().max_file_bytes;
    let content = read_utf8_bounded(&canonical, max_bytes)?;

    let parent = canonical
        .parent()
        .ok_or_else(|| "cannot determine parent directory".to_string())?;
    let file_name = canonical
        .file_name()
        .and_then(|n| n.to_str())
        .ok_or_else(|| "filename is not valid UTF-8".to_string())?
        .to_string();

    let project_root = ProjectRoot::from_dir(parent).map_err(|err| err.to_string())?;
    let worker = state.worker()?;

    let generation = {
        let mut session = state
            .session()
            .lock()
            .map_err(|_| "session mutex poisoned".to_string())?;
        session.project_root = Some(project_root.clone());
        session.active_file = Some(canonical.clone());
        session.entry_rel = file_name.clone();
        session.generation = session.generation.saturating_add(1);
        session.generation
    };

    worker
        .schedule_compile(CompileJob {
            generation,
            project_root: Some(project_root),
            entry_rel: file_name.clone(),
            content: content.clone(),
        })
        .map_err(|err| err.to_string())?;

    Ok(Some(DocumentPayload {
        file_name,
        display_path: Some(canonical.display().to_string()),
        content,
        generation,
    }))
}

/// Saves buffer contents atomically to the active file, or opens Save As if unsaved.
#[tauri::command]
pub async fn save_document(
    app: AppHandle,
    state: State<'_, AppState>,
    content: String,
) -> Result<Option<SaveResult>, String> {
    let max_bytes = state.limits().max_file_bytes;
    if content.len() as u64 > max_bytes {
        return Err(format!(
            "buffer exceeds maximum size ({} > {max_bytes} bytes)",
            content.len()
        ));
    }

    let existing = {
        let session = state
            .session()
            .lock()
            .map_err(|_| "session mutex poisoned".to_string())?;
        session.active_file.clone()
    };

    if let Some(target) = existing {
        write_file_atomic(&target, &content)?;
        let file_name = target
            .file_name()
            .and_then(|n| n.to_str())
            .unwrap_or("main.typ")
            .to_string();
        return Ok(Some(SaveResult {
            file_name,
            display_path: target.display().to_string(),
        }));
    }

    save_document_as(app, state, content).await
}

/// Opens a native Save dialog and writes buffer contents atomically, updating project root.
#[tauri::command]
pub async fn save_document_as(
    app: AppHandle,
    state: State<'_, AppState>,
    content: String,
) -> Result<Option<SaveResult>, String> {
    let max_bytes = state.limits().max_file_bytes;
    if content.len() as u64 > max_bytes {
        return Err(format!(
            "buffer exceeds maximum size ({} > {max_bytes} bytes)",
            content.len()
        ));
    }

    let suggested = {
        let session = state
            .session()
            .lock()
            .map_err(|_| "session mutex poisoned".to_string())?;
        session.entry_rel.clone()
    };

    let dialog_app = app.clone();
    let picked = tauri::async_runtime::spawn_blocking(move || {
        dialog_app
            .dialog()
            .file()
            .add_filter("Typst Document", &["typ"])
            .set_file_name(&suggested)
            .blocking_save_file()
    })
    .await
    .map_err(|err| format!("save dialog task failed: {err}"))?;

    let Some(file_path) = picked else {
        return Ok(None);
    };

    let mut target = file_path
        .into_path()
        .map_err(|err| format!("selected save path is invalid: {err}"))?;
    if target.extension().is_none() {
        target.set_extension("typ");
    }

    write_file_atomic(&target, &content)?;
    let canonical = fs::canonicalize(&target)
        .map_err(|err| format!("cannot canonicalize saved file: {err}"))?;
    let parent = canonical
        .parent()
        .ok_or_else(|| "cannot determine parent directory".to_string())?;
    let file_name = canonical
        .file_name()
        .and_then(|n| n.to_str())
        .ok_or_else(|| "filename is not valid UTF-8".to_string())?
        .to_string();

    let project_root = ProjectRoot::from_dir(parent).map_err(|err| err.to_string())?;
    let worker = state.worker()?;

    let generation = {
        let mut session = state
            .session()
            .lock()
            .map_err(|_| "session mutex poisoned".to_string())?;
        session.project_root = Some(project_root.clone());
        session.active_file = Some(canonical.clone());
        session.entry_rel = file_name.clone();
        session.generation = session.generation.saturating_add(1);
        session.generation
    };

    worker
        .schedule_compile(CompileJob {
            generation,
            project_root: Some(project_root),
            entry_rel: file_name.clone(),
            content,
        })
        .map_err(|err| err.to_string())?;

    Ok(Some(SaveResult {
        file_name,
        display_path: canonical.display().to_string(),
    }))
}

/// Schedules an asynchronous recompile for the edited in-memory buffer.
#[tauri::command]
pub fn update_buffer(state: State<'_, AppState>, content: String) -> Result<u64, String> {
    let max_bytes = state.limits().max_file_bytes;
    if content.len() as u64 > max_bytes {
        return Err(format!(
            "buffer exceeds maximum size ({} > {max_bytes} bytes)",
            content.len()
        ));
    }

    let worker = state.worker()?;
    let (generation, project_root, entry_rel) = {
        let mut session = state
            .session()
            .lock()
            .map_err(|_| "session mutex poisoned".to_string())?;
        session.generation = session.generation.saturating_add(1);
        (
            session.generation,
            session.project_root.clone(),
            session.entry_rel.clone(),
        )
    };

    worker
        .schedule_compile(CompileJob {
            generation,
            project_root,
            entry_rel,
            content,
        })
        .map_err(|err| err.to_string())?;

    Ok(generation)
}

/// Returns the most recently completed compilation snapshot, if any.
#[tauri::command]
pub fn get_latest_snapshot(state: State<'_, AppState>) -> Result<Option<CompileSnapshot>, String> {
    let session = state
        .session()
        .lock()
        .map_err(|_| "session mutex poisoned".to_string())?;
    Ok(session.latest_snapshot.clone())
}

/// Rasterizes a preview page as raw binary PNG bytes (`ArrayBuffer` in WebView; zero Base64).
#[tauri::command]
pub async fn render_preview_page(
    state: State<'_, AppState>,
    generation: u64,
    page_index: usize,
    dpi: u16,
) -> Result<Response, String> {
    let worker = state.worker()?;
    let png = tauri::async_runtime::spawn_blocking(move || {
        worker
            .render_page_png(generation, page_index, dpi)
            .map_err(|err| err.to_string())
    })
    .await
    .map_err(|err| format!("render task failed: {err}"))??;
    Ok(Response::new(png))
}

fn read_utf8_bounded(path: &Path, max_bytes: u64) -> Result<String, String> {
    let file = fs::File::open(path).map_err(|err| format!("cannot open file: {err}"))?;
    let meta = file
        .metadata()
        .map_err(|err| format!("cannot stat file: {err}"))?;
    if !meta.is_file() {
        return Err("selected path is not a regular file".to_string());
    }
    if meta.len() > max_bytes {
        return Err(format!(
            "file exceeds maximum supported size ({} > {max_bytes} bytes)",
            meta.len()
        ));
    }
    let mut buf = Vec::new();
    file.take(max_bytes.saturating_add(1))
        .read_to_end(&mut buf)
        .map_err(|err| format!("cannot read file: {err}"))?;
    if buf.len() as u64 > max_bytes {
        return Err(format!(
            "file grew beyond maximum supported size while reading (> {max_bytes} bytes)"
        ));
    }
    String::from_utf8(buf).map_err(|err| format!("cannot read UTF-8 file: {err}"))
}

fn write_file_atomic(target: &Path, content: &str) -> Result<(), String> {
    let parent = target
        .parent()
        .ok_or_else(|| "cannot resolve target parent directory".to_string())?;
    #[cfg(unix)]
    let existing_perms = fs::metadata(target).ok().map(|m| m.permissions());

    let pid = std::process::id();
    let seq = SAVE_COUNTER.fetch_add(1, Ordering::Relaxed);
    let nonce = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let tmp_name = format!(".satzwerk-save-{pid}-{seq}-{nonce}.tmp");
    let tmp_path: PathBuf = parent.join(tmp_name);

    let write_res = (|| -> Result<(), std::io::Error> {
        let mut file = fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&tmp_path)?;
        file.write_all(content.as_bytes())?;
        file.sync_all()?;
        Ok(())
    })();

    if let Err(err) = write_res {
        let _ = fs::remove_file(&tmp_path);
        return Err(format!("failed to write temporary file: {err}"));
    }

    #[cfg(unix)]
    if let Some(perms) = existing_perms {
        let _ = fs::set_permissions(&tmp_path, perms);
    }

    if let Err(err) = fs::rename(&tmp_path, target) {
        let _ = fs::remove_file(&tmp_path);
        return Err(format!("failed to replace target file atomically: {err}"));
    }

    Ok(())
}

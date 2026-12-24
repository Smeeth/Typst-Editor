// src-tauri/src/lib.rs
// Shared Tauri v2 application builder for Desktop (and future Mobile targets).
// SPDX-License-Identifier: GPL-3.0-or-later

mod commands;
mod state;

use std::sync::Arc;

use tauri::{Emitter, Manager};
use typst_editor_core::spawn_compile_worker;

use state::AppState;

/// Launches the Satzwerk Tauri v2 desktop shell.
pub fn run() {
    let app = tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .manage(AppState::new())
        .setup(|app| {
            let app_handle = app.handle().clone();
            let limits = app.state::<AppState>().limits();
            let worker = spawn_compile_worker(
                limits,
                Arc::new(move |snapshot| {
                    let state = app_handle.state::<AppState>();
                    if let Ok(mut session) = state.session().lock() {
                        let is_newer = session
                            .latest_snapshot
                            .as_ref()
                            .is_none_or(|prev| snapshot.generation >= prev.generation);
                        if is_newer {
                            session.latest_snapshot = Some(snapshot.clone());
                        }
                    }
                    let _ = app_handle.emit("compile-finished", &snapshot);
                }),
            )
            .map_err(|err| Box::new(err) as Box<dyn std::error::Error>)?;
            app.state::<AppState>().set_worker(worker);
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![
            commands::get_app_status,
            commands::new_document,
            commands::open_document,
            commands::save_document,
            commands::save_document_as,
            commands::update_buffer,
            commands::get_latest_snapshot,
            commands::render_preview_page,
        ])
        .build(tauri::generate_context!());

    match app {
        Ok(application) => application.run(|_, _| {}),
        Err(err) => {
            eprintln!("error while building Satzwerk Tauri application: {err}");
            std::process::exit(1);
        }
    }
}

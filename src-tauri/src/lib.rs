// src-tauri/src/lib.rs
// Shared Tauri v2 application builder for Desktop (and future Mobile targets).
// SPDX-License-Identifier: GPL-3.0-or-later

mod commands;
mod state;

use state::AppState;

/// Launches the Satzwerk Tauri v2 desktop shell.
pub fn run() {
    let app = tauri::Builder::default()
        .manage(AppState::new())
        .invoke_handler(tauri::generate_handler![commands::get_app_status])
        .build(tauri::generate_context!());

    match app {
        Ok(application) => application.run(|_, _| {}),
        Err(err) => {
            eprintln!("error while building Satzwerk Tauri application: {err}");
            std::process::exit(1);
        }
    }
}

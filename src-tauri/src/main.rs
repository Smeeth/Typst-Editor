// src-tauri/src/main.rs
// Desktop binary entrypoint delegating to satzwerk_lib::run.
// SPDX-License-Identifier: GPL-3.0-or-later

#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

fn main() {
    satzwerk_lib::run();
}

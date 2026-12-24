// frontend/src/ipc.ts
// Typed Tauri v2 IPC wrapper and status helpers for Satzwerk.
// SPDX-License-Identifier: GPL-3.0-or-later

import { invoke } from "@tauri-apps/api/core";

export interface CoreStatus {
  app_name: string;
  core_crate: string;
  core_version: string;
  license: string;
  offline_only: boolean;
  telemetry_enabled: boolean;
}

export interface StatusViewModel {
  source: "tauri-ipc" | "browser-preview";
  status: CoreStatus;
}

export function isTauriRuntime(): boolean {
  return typeof window !== "undefined" && "__TAURI_INTERNALS__" in window;
}

export function formatStatusSummary(status: CoreStatus): string {
  const net = status.offline_only ? "offline-only" : "network-enabled";
  const tel = status.telemetry_enabled ? "telemetry-on" : "zero-telemetry";
  return `${status.app_name} · ${status.core_crate} v${status.core_version} · ${net} · ${tel}`;
}

export async function fetchAppStatus(): Promise<StatusViewModel> {
  if (!isTauriRuntime()) {
    return {
      source: "browser-preview",
      status: {
        app_name: "Satzwerk",
        core_crate: "typst-editor-core",
        core_version: "0.1.0",
        license: "GPL-3.0-or-later",
        offline_only: true,
        telemetry_enabled: false,
      },
    };
  }
  const status = await invoke<CoreStatus>("get_app_status");
  return { source: "tauri-ipc", status };
}

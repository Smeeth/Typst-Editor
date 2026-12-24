// frontend/src/ipc.ts
// Typed Tauri v2 IPC wrapper and pure helpers for Satzwerk's M1 split-view editor.
// SPDX-License-Identifier: GPL-3.0-or-later

import { invoke } from "@tauri-apps/api/core";
import { listen, type UnlistenFn } from "@tauri-apps/api/event";

export interface CoreStatus {
  app_name: string;
  core_crate: string;
  core_version: string;
  license: string;
  offline_only: boolean;
  telemetry_enabled: boolean;
}

export interface DiagnosticSpan {
  path: string;
  start_line: number;
  start_col: number;
  end_line: number;
  end_col: number;
}

export interface DiagnosticItem {
  severity: "error" | "warning";
  message: string;
  hints: string[];
  span: DiagnosticSpan | null;
}

export interface PageMeta {
  page_index: number;
  width_pt: number;
  height_pt: number;
}

export interface CompileSnapshot {
  generation: number;
  ok: boolean;
  pages: PageMeta[];
  diagnostics: DiagnosticItem[];
  compile_ms: number;
  truncated: boolean;
}

export interface DocumentPayload {
  file_name: string;
  display_path: string | null;
  content: string;
  generation: number;
}

export interface SaveResult {
  file_name: string;
  display_path: string;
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

export function clampDpi(dpi: number): number {
  if (!Number.isFinite(dpi)) return 144;
  return Math.max(72, Math.min(288, Math.round(dpi)));
}

export function formatCompileBadge(snapshot: CompileSnapshot | null): string {
  if (!snapshot) return "Compiling...";
  const errors = snapshot.diagnostics.filter(
    (d) => d.severity === "error",
  ).length;
  const warnings = snapshot.diagnostics.filter(
    (d) => d.severity === "warning",
  ).length;
  if (!snapshot.ok || errors > 0) {
    const label = errors === 1 ? "error" : "errors";
    return `${errors} ${label} · ${snapshot.compile_ms} ms`;
  }
  const pageLabel = snapshot.pages.length === 1 ? "page" : "pages";
  const warnSuffix = warnings > 0 ? ` · ${warnings} warn` : "";
  return `Ready · ${snapshot.pages.length} ${pageLabel} · ${snapshot.compile_ms} ms${warnSuffix}`;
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

export async function newDocument(): Promise<DocumentPayload> {
  return invoke<DocumentPayload>("new_document");
}

export async function openDocument(): Promise<DocumentPayload | null> {
  return invoke<DocumentPayload | null>("open_document");
}

export async function saveDocument(
  content: string,
): Promise<SaveResult | null> {
  return invoke<SaveResult | null>("save_document", { content });
}

export async function saveDocumentAs(
  content: string,
): Promise<SaveResult | null> {
  return invoke<SaveResult | null>("save_document_as", { content });
}

export async function updateBuffer(content: string): Promise<number> {
  return invoke<number>("update_buffer", { content });
}

export async function getLatestSnapshot(): Promise<CompileSnapshot | null> {
  return invoke<CompileSnapshot | null>("get_latest_snapshot");
}

export async function renderPreviewPage(
  generation: number,
  pageIndex: number,
  dpi: number,
): Promise<Uint8Array> {
  const bytes = await invoke<ArrayBuffer>("render_preview_page", {
    generation,
    pageIndex,
    dpi: clampDpi(dpi),
  });
  return new Uint8Array(bytes);
}

export async function onCompileFinished(
  handler: (snapshot: CompileSnapshot) => void,
): Promise<UnlistenFn> {
  return listen<CompileSnapshot>("compile-finished", (event) => {
    handler(event.payload);
  });
}

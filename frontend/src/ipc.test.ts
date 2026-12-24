// frontend/src/ipc.test.ts
// Unit tests for typed IPC helpers using Node's built-in test runner.
// SPDX-License-Identifier: GPL-3.0-or-later

import assert from "node:assert/strict";
import test from "node:test";
import {
  type CompileSnapshot,
  type CoreStatus,
  clampDpi,
  formatCompileBadge,
  formatStatusSummary,
} from "./ipc.ts";

test("formatStatusSummary renders offline zero-telemetry snapshot cleanly", () => {
  const status: CoreStatus = {
    app_name: "Satzwerk",
    core_crate: "typst-editor-core",
    core_version: "0.1.0",
    license: "GPL-3.0-or-later",
    offline_only: true,
    telemetry_enabled: false,
  };
  assert.equal(
    formatStatusSummary(status),
    "Satzwerk · typst-editor-core v0.1.0 · offline-only · zero-telemetry",
  );
});

test("clampDpi keeps rasterization requests within safe bounds", () => {
  assert.equal(clampDpi(10), 72);
  assert.equal(clampDpi(144.4), 144);
  assert.equal(clampDpi(999), 288);
  assert.equal(clampDpi(Number.NaN), 144);
});

test("formatCompileBadge summarizes success and error states", () => {
  const okSnap: CompileSnapshot = {
    generation: 2,
    ok: true,
    pages: [{ page_index: 0, width_pt: 595, height_pt: 842 }],
    diagnostics: [],
    compile_ms: 14,
    truncated: false,
  };
  assert.equal(formatCompileBadge(okSnap), "Ready · 1 page · 14 ms");

  const errSnap: CompileSnapshot = {
    generation: 3,
    ok: false,
    pages: [],
    diagnostics: [
      { severity: "error", message: "boom", hints: [], span: null },
      { severity: "error", message: "boom 2", hints: [], span: null },
    ],
    compile_ms: 9,
    truncated: false,
  };
  assert.equal(formatCompileBadge(errSnap), "2 errors · 9 ms");
});

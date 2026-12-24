// frontend/src/ipc.test.ts
// Unit tests for typed IPC helpers using Node's built-in test runner.
// SPDX-License-Identifier: GPL-3.0-or-later

import assert from "node:assert/strict";
import test from "node:test";
import { type CoreStatus, formatStatusSummary } from "./ipc.ts";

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

// frontend/scripts/run-tauri.mjs
// Run Tauri v2 CLI from the repository root with rustup's cargo bin directory on PATH.
// SPDX-License-Identifier: GPL-3.0-or-later

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const frontendDir = path.resolve(scriptDir, "..");
const repoRoot = path.resolve(frontendDir, "..");
const tauriJs = path.join(
  frontendDir,
  "node_modules",
  "@tauri-apps",
  "cli",
  "tauri.js",
);

if (!fs.existsSync(tauriJs)) {
  console.error(
    "[FAIL] @tauri-apps/cli not found. Run pnpm --dir frontend install first.",
  );
  process.exit(1);
}

const env = { ...process.env };
const homeDir = process.platform === "win32" ? env.USERPROFILE : env.HOME;
if (homeDir) {
  const cargoBin = path.join(homeDir, ".cargo", "bin");
  if (fs.existsSync(cargoBin)) {
    const pathKey =
      Object.keys(env).find((k) => k.toLowerCase() === "path") ?? "PATH";
    const current = env[pathKey] ?? "";
    const parts = current.split(path.delimiter);
    if (!parts.includes(cargoBin)) {
      env[pathKey] = current
        ? `${cargoBin}${path.delimiter}${current}`
        : cargoBin;
    }
  }
}

const args = process.argv.slice(2);
const result = spawnSync(process.execPath, [tauriJs, ...args], {
  cwd: repoRoot,
  env,
  stdio: "inherit",
});

if (result.error) {
  console.error(`[FAIL] Failed to launch Tauri CLI: ${result.error.message}`);
  process.exit(1);
}

process.exit(result.status ?? 1);

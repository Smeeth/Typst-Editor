// frontend/vite.config.ts
// Vite bundler configuration for Satzwerk's thin local-only WebView frontend.
// SPDX-License-Identifier: GPL-3.0-or-later

import { defineConfig } from "vite";

export default defineConfig({
  clearScreen: false,
  server: {
    host: "127.0.0.1",
    port: 1420,
    strictPort: true,
  },
  build: {
    outDir: "dist",
    emptyOutDir: true,
    target: "es2022",
  },
});

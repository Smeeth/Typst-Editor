// frontend/src/main.ts
// Safe DOM bootstrap for the Satzwerk M0 Tauri v2 desktop shell (zero innerHTML).
// SPDX-License-Identifier: GPL-3.0-or-later

import "./styles.css";
import { fetchAppStatus, formatStatusSummary } from "./ipc";

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  className?: string,
  text?: string,
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}

function addKvRow(list: HTMLDListElement, label: string, value: string): void {
  list.append(el("dt", undefined, label), el("dd", undefined, value));
}

async function mount(): Promise<void> {
  const root = document.getElementById("app");
  if (!root) return;

  const shell = el("main", "shell");
  const header = el("header", "header");
  const titleGroup = el("div", "title-group");
  titleGroup.append(
    el("h1", undefined, "Satzwerk"),
    el(
      "p",
      undefined,
      "Independent Offline Editor for Typst · Milestone M0 Shell",
    ),
  );

  const badge = el("div", "badge");
  badge.append(el("span", "dot"), el("span", undefined, "Loading core..."));
  header.append(titleGroup, badge);

  const grid = el("section", "grid");

  const coreCard = el("article", "card");
  coreCard.append(el("h2", undefined, "Rust Core & IPC"));
  const coreKv = el("dl", "kv");
  coreCard.append(coreKv);

  const secCard = el("article", "card");
  secCard.append(el("h2", undefined, "Active Security Posture"));
  const pillars = el("ul", "pillar-list");
  for (const item of [
    "Offline-first & zero outbound telemetry",
    "Strict CSP (no unsafe-eval, no external origins)",
    "Minimal Tauri v2 capabilities (core:default only)",
    "Pure Rust core with path-traversal defense seed",
    "Automated GPL-3.0-or-later license gates",
  ]) {
    pillars.append(el("li", undefined, item));
  }
  secCard.append(pillars);

  const nextCard = el("article", "card");
  nextCard.append(el("h2", undefined, "Next Milestone (M1)"));
  const nextList = el("ul", "pillar-list");
  for (const item of [
    "Canonicalized VFS jail & in-memory overlay",
    "Async Typst compile/render worker (comemo)",
    "CodeMirror 6 split-view & live PNG preview",
    "Clickable inline compiler diagnostics",
  ]) {
    nextList.append(el("li", undefined, item));
  }
  nextCard.append(nextList);

  grid.append(coreCard, secCard, nextCard);

  const disclaimer = el(
    "footer",
    "disclaimer",
    "Trademark & Brand Notice: Satzwerk is an independent, unofficial open-source project licensed under GNU GPL-3.0-or-later. It is not affiliated with, sponsored by, or endorsed by Typst GmbH.",
  );

  shell.append(header, grid, disclaimer);
  root.replaceChildren(shell);

  try {
    const { source, status } = await fetchAppStatus();
    const badgeLabel = badge.lastChild;
    if (badgeLabel) {
      badgeLabel.textContent =
        source === "tauri-ipc" ? "Core IPC connected" : "Browser preview";
    }
    addKvRow(coreKv, "Application", status.app_name);
    addKvRow(coreKv, "Domain Crate", status.core_crate);
    addKvRow(coreKv, "Version", status.core_version);
    addKvRow(coreKv, "License", status.license);
    addKvRow(coreKv, "Offline-Only", status.offline_only ? "Yes" : "No");
    addKvRow(
      coreKv,
      "Telemetry",
      status.telemetry_enabled ? "Enabled" : "Disabled",
    );
    addKvRow(
      coreKv,
      "Transport",
      source === "tauri-ipc" ? "Tauri v2 invoke" : "Static fallback",
    );
    addKvRow(coreKv, "Summary", formatStatusSummary(status));
  } catch (err) {
    const badgeLabel = badge.lastChild;
    if (badgeLabel) badgeLabel.textContent = "IPC error";
    addKvRow(coreKv, "Error", err instanceof Error ? err.message : String(err));
  }
}

void mount();

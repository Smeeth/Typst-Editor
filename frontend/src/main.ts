// frontend/src/main.ts
// Safe DOM bootstrap for Satzwerk's M1 split-view offline Typst editor (zero innerHTML).
// SPDX-License-Identifier: GPL-3.0-or-later

import "./styles.css";
import { createTypstEditor, type EditorController } from "./editor/editor";
import {
  type CompileSnapshot,
  formatCompileBadge,
  isTauriRuntime,
  newDocument,
  onCompileFinished,
  openDocument,
  saveDocument,
  saveDocumentAs,
  updateBuffer,
} from "./ipc";
import { createPreviewViewport } from "./preview/preview";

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

const BROWSER_FALLBACK_DOC = `= Satzwerk (Browser Preview)\n\nOpen this project via \`pnpm --dir frontend run tauri dev\` to compile and render Typst natively offline.\n`;

async function mount(): Promise<void> {
  const root = document.getElementById("app");
  if (!root) return;

  const workbench = el("div", "workbench");
  const toolbar = el("header", "toolbar");

  const leftGroup = el("div", "toolbar-group");
  const brand = el("span", "brand", "Satzwerk");
  const btnNew = el("button", "btn", "New");
  const btnOpen = el("button", "btn", "Open");
  const btnSave = el("button", "btn", "Save");
  const btnSaveAs = el("button", "btn", "Save As");
  const fileLabel = el("span", "file-label", "main.typ");
  const dirtyDot = el("span", "dirty-dot", "");
  leftGroup.append(
    brand,
    btnNew,
    btnOpen,
    btnSave,
    btnSaveAs,
    fileLabel,
    dirtyDot,
  );

  const rightGroup = el("div", "toolbar-group");
  const statusPill = el("span", "pill", "Initializing...");
  const btnZoomOut = el("button", "btn", "−");
  const zoomLabel = el("span", "zoom-label", "100%");
  const btnZoomIn = el("button", "btn", "+");
  const offlinePill = el("span", "pill offline", "Offline · Zero Telemetry");
  rightGroup.append(statusPill, btnZoomOut, zoomLabel, btnZoomIn, offlinePill);

  toolbar.append(leftGroup, rightGroup);

  const split = el("div", "split");
  const editorPane = el("section", "editor-pane");
  const splitter = el("div", "splitter");
  const previewPane = el("section", "preview-pane");
  split.append(editorPane, splitter, previewPane);

  const diagPanel = el("aside", "diag-panel hidden");

  workbench.append(toolbar, split, diagPanel);
  root.replaceChildren(workbench);

  let dirty = false;
  let zoom = 1;
  let debounceTimer: number | undefined;
  let latestDispatchedGen = 0;
  let activeEntryPath = "main.typ";

  function clearPendingCompile(): void {
    if (debounceTimer !== undefined) {
      window.clearTimeout(debounceTimer);
      debounceTimer = undefined;
    }
  }

  function setDirty(value: boolean): void {
    dirty = value;
    dirtyDot.textContent = dirty ? "•" : "";
  }

  function setFileDisplay(name: string, fullPath: string | null): void {
    activeEntryPath = name;
    fileLabel.textContent = name;
    fileLabel.title = fullPath ?? "Unsaved scratch document";
  }

  function renderDiagnostics(
    snapshot: CompileSnapshot,
    editor: EditorController,
  ): void {
    if (snapshot.diagnostics.length === 0) {
      diagPanel.classList.add("hidden");
      diagPanel.replaceChildren();
      return;
    }
    const fragment = document.createDocumentFragment();
    for (const diag of snapshot.diagnostics) {
      const row = el("button", "diag-row");
      row.type = "button";
      const sev = el("span", `diag-sev ${diag.severity}`, diag.severity);
      const locText = diag.span
        ? `${diag.span.path || "main.typ"}:${diag.span.start_line}:${diag.span.start_col}`
        : "global";
      const loc = el("span", "diag-loc", locText);
      const msgText =
        diag.hints.length > 0
          ? `${diag.message} (${diag.hints.join("; ")})`
          : diag.message;
      const msg = el("span", "diag-msg", msgText);
      row.append(sev, loc, msg);
      const isInActiveEntry =
        diag.span !== null &&
        (!diag.span.path || diag.span.path === activeEntryPath);
      if (isInActiveEntry && diag.span) {
        const targetLine = diag.span.start_line;
        const targetCol = diag.span.start_col;
        row.addEventListener("click", () => {
          editor.jumpTo(targetLine, targetCol);
        });
      } else {
        row.disabled = true;
        row.title = diag.span?.path
          ? `Diagnostic in imported file: ${diag.span.path}`
          : "Global diagnostic";
      }
      fragment.append(row);
    }
    diagPanel.replaceChildren(fragment);
    diagPanel.classList.remove("hidden");
  }

  const preview = createPreviewViewport(previewPane, zoom);

  const editor = createTypstEditor(editorPane, "", (text) => {
    setDirty(true);
    if (!isTauriRuntime()) return;
    if (debounceTimer !== undefined) window.clearTimeout(debounceTimer);
    statusPill.className = "pill";
    statusPill.textContent = "Compiling...";
    debounceTimer = window.setTimeout(() => {
      void updateBuffer(text)
        .then((gen) => {
          latestDispatchedGen = Math.max(latestDispatchedGen, gen);
        })
        .catch((err) => {
          statusPill.className = "pill err";
          statusPill.textContent =
            err instanceof Error ? err.message : String(err);
        });
    }, 120);
  });

  function applyZoom(next: number): void {
    zoom = Math.max(0.5, Math.min(2.5, Math.round(next * 10) / 10));
    zoomLabel.textContent = `${Math.round(zoom * 100)}%`;
    preview.setZoom(zoom);
  }

  btnZoomOut.addEventListener("click", () => applyZoom(zoom - 0.1));
  btnZoomIn.addEventListener("click", () => applyZoom(zoom + 0.1));

  // Draggable vertical split pane
  let isDragging = false;
  splitter.addEventListener("pointerdown", (ev) => {
    isDragging = true;
    splitter.classList.add("dragging");
    splitter.setPointerCapture(ev.pointerId);
  });
  splitter.addEventListener("pointermove", (ev) => {
    if (!isDragging) return;
    const rect = split.getBoundingClientRect();
    const pct = Math.max(
      20,
      Math.min(80, ((ev.clientX - rect.left) / rect.width) * 100),
    );
    editorPane.style.width = `${pct}%`;
  });
  const endDrag = (): void => {
    isDragging = false;
    splitter.classList.remove("dragging");
  };
  splitter.addEventListener("pointerup", endDrag);
  splitter.addEventListener("pointercancel", endDrag);

  async function handleNew(): Promise<void> {
    if (!isTauriRuntime()) return;
    clearPendingCompile();
    try {
      const payload = await newDocument();
      editor.setValue(payload.content);
      setFileDisplay(payload.file_name, payload.display_path);
      setDirty(false);
      latestDispatchedGen = Math.max(latestDispatchedGen, payload.generation);
    } catch (err) {
      statusPill.className = "pill err";
      statusPill.textContent = err instanceof Error ? err.message : String(err);
    }
  }

  async function handleOpen(): Promise<void> {
    if (!isTauriRuntime()) return;
    try {
      const payload = await openDocument();
      if (!payload) return;
      clearPendingCompile();
      editor.setValue(payload.content);
      setFileDisplay(payload.file_name, payload.display_path);
      setDirty(false);
      latestDispatchedGen = Math.max(latestDispatchedGen, payload.generation);
    } catch (err) {
      statusPill.className = "pill err";
      statusPill.textContent = err instanceof Error ? err.message : String(err);
    }
  }

  async function handleSave(): Promise<void> {
    if (!isTauriRuntime()) return;
    try {
      const saved = await saveDocument(editor.getValue());
      if (!saved) return;
      setFileDisplay(saved.file_name, saved.display_path);
      setDirty(false);
    } catch (err) {
      statusPill.className = "pill err";
      statusPill.textContent = err instanceof Error ? err.message : String(err);
    }
  }

  async function handleSaveAs(): Promise<void> {
    if (!isTauriRuntime()) return;
    try {
      const saved = await saveDocumentAs(editor.getValue());
      if (!saved) return;
      setFileDisplay(saved.file_name, saved.display_path);
      setDirty(false);
    } catch (err) {
      statusPill.className = "pill err";
      statusPill.textContent = err instanceof Error ? err.message : String(err);
    }
  }

  btnNew.addEventListener("click", () => void handleNew());
  btnOpen.addEventListener("click", () => void handleOpen());
  btnSave.addEventListener("click", () => void handleSave());
  btnSaveAs.addEventListener("click", () => void handleSaveAs());

  window.addEventListener("keydown", (ev) => {
    if (!(ev.ctrlKey || ev.metaKey)) return;
    const key = ev.key.toLowerCase();
    if (key === "n") {
      ev.preventDefault();
      void handleNew();
    } else if (key === "o") {
      ev.preventDefault();
      void handleOpen();
    } else if (key === "s" && ev.shiftKey) {
      ev.preventDefault();
      void handleSaveAs();
    } else if (key === "s") {
      ev.preventDefault();
      void handleSave();
    } else if (key === "=" || key === "+") {
      ev.preventDefault();
      applyZoom(zoom + 0.1);
    } else if (key === "-") {
      ev.preventDefault();
      applyZoom(zoom - 0.1);
    } else if (key === "0") {
      ev.preventDefault();
      applyZoom(1);
    }
  });

  window.addEventListener("beforeunload", () => {
    clearPendingCompile();
    preview.destroy();
    editor.destroy();
  });

  if (isTauriRuntime()) {
    await onCompileFinished((snapshot) => {
      if (snapshot.generation < latestDispatchedGen) return;
      statusPill.className = snapshot.ok ? "pill ok" : "pill err";
      statusPill.textContent = formatCompileBadge(snapshot);
      editor.setDiagnostics(snapshot.diagnostics, activeEntryPath);
      renderDiagnostics(snapshot, editor);
      preview.updateSnapshot(snapshot);
    });
    await handleNew();
  } else {
    editor.setValue(BROWSER_FALLBACK_DOC);
    statusPill.className = "pill";
    statusPill.textContent = "Browser preview (no Tauri IPC)";
  }
}

void mount();

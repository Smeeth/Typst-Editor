// frontend/src/preview/preview.ts
// Lazy virtualized multi-page PNG preview viewport using binary Tauri IPC and Blob URLs.
// SPDX-License-Identifier: GPL-3.0-or-later

import { type CompileSnapshot, clampDpi, renderPreviewPage } from "../ipc";

export interface PreviewController {
  updateSnapshot(snapshot: CompileSnapshot): void;
  setZoom(zoom: number): void;
  destroy(): void;
}

export function createPreviewViewport(
  container: HTMLElement,
  initialZoom = 1,
): PreviewController {
  let activeGeneration = 0;
  let currentPages: CompileSnapshot["pages"] = [];
  let zoom = initialZoom;
  let observer: IntersectionObserver | null = null;
  const activeUrls: string[] = [];
  const inFlight = new Set<string>();

  function revokeUrls(): void {
    while (activeUrls.length > 0) {
      const url = activeUrls.pop();
      if (url) URL.revokeObjectURL(url);
    }
    inFlight.clear();
  }

  function disconnectObserver(): void {
    if (observer) {
      observer.disconnect();
      observer = null;
    }
  }

  function effectiveDpi(): number {
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    return clampDpi(96 * zoom * dpr);
  }

  async function loadPageImage(
    img: HTMLImageElement,
    generation: number,
    pageIndex: number,
  ): Promise<void> {
    const dpi = effectiveDpi();
    const key = `${generation}:${pageIndex}:${dpi}`;
    if (img.dataset.loadedKey === key || inFlight.has(key)) return;
    inFlight.add(key);

    try {
      const pngBytes = await renderPreviewPage(generation, pageIndex, dpi);
      if (generation !== activeGeneration || !img.isConnected) return;
      const copy = new Uint8Array(pngBytes.byteLength);
      copy.set(pngBytes);
      const blob = new Blob([copy], { type: "image/png" });
      const url = URL.createObjectURL(blob);
      activeUrls.push(url);
      img.src = url;
      img.dataset.loadedKey = key;
      img.classList.add("loaded");
    } catch {
      // Stale generation or cancelled request: leave placeholder quietly.
    } finally {
      inFlight.delete(key);
    }
  }

  function rebuild(): void {
    disconnectObserver();
    revokeUrls();

    if (currentPages.length === 0) {
      const empty = document.createElement("div");
      empty.className = "preview-empty";
      empty.textContent = "Waiting for valid Typst compilation output...";
      container.replaceChildren(empty);
      return;
    }

    const fragment = document.createDocumentFragment();
    const pxPerPt = (96 / 72) * zoom;
    const gen = activeGeneration;

    observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue;
          const img = entry.target.querySelector("img");
          const idx = Number(
            (entry.target as HTMLElement).dataset.pageIndex ?? "0",
          );
          if (img instanceof HTMLImageElement) {
            void loadPageImage(img, gen, idx);
          }
        }
      },
      { root: container, rootMargin: "300px 0px" },
    );

    for (const page of currentPages) {
      const sheet = document.createElement("div");
      sheet.className = "preview-page";
      sheet.dataset.pageIndex = String(page.page_index);
      sheet.style.width = `${Math.round(page.width_pt * pxPerPt)}px`;
      sheet.style.height = `${Math.round(page.height_pt * pxPerPt)}px`;

      const img = document.createElement("img");
      img.alt = `Rendered Typst page ${page.page_index + 1}`;
      img.draggable = false;
      sheet.append(img);
      fragment.append(sheet);
      observer.observe(sheet);
    }

    container.replaceChildren(fragment);
  }

  return {
    updateSnapshot(snapshot: CompileSnapshot): void {
      if (!snapshot.ok) {
        // Keep last valid preview visible on transient typing syntax errors.
        return;
      }
      if (snapshot.generation < activeGeneration) {
        return;
      }
      activeGeneration = snapshot.generation;
      currentPages = snapshot.pages;
      rebuild();
    },
    setZoom(nextZoom: number): void {
      const clamped = Math.max(0.5, Math.min(2.5, nextZoom));
      if (Math.abs(clamped - zoom) < 0.001) return;
      zoom = clamped;
      if (activeGeneration > 0 && currentPages.length > 0) {
        rebuild();
      }
    },
    destroy(): void {
      disconnectObserver();
      revokeUrls();
    },
  };
}

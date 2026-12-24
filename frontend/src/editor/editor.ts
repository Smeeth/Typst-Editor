// frontend/src/editor/editor.ts
// CodeMirror 6 wrapper with inline diagnostics, keyboard workflows, and jump navigation.
// SPDX-License-Identifier: GPL-3.0-or-later

import {
  defaultKeymap,
  history,
  historyKeymap,
  indentWithTab,
} from "@codemirror/commands";
import { bracketMatching, indentOnInput } from "@codemirror/language";
import { type Diagnostic, lintGutter, setDiagnostics } from "@codemirror/lint";
import { highlightSelectionMatches, searchKeymap } from "@codemirror/search";
import { Annotation, EditorState } from "@codemirror/state";
import {
  drawSelection,
  EditorView,
  highlightActiveLine,
  highlightActiveLineGutter,
  keymap,
  lineNumbers,
} from "@codemirror/view";

import type { DiagnosticItem } from "../ipc";
import { typstLanguageExtension } from "./typst-lang";

const externalUpdate = Annotation.define<boolean>();

const satzwerkTheme = EditorView.theme({
  "&": {
    height: "100%",
    backgroundColor: "var(--editor-bg)",
    color: "var(--text)",
    fontSize: "14px",
    fontFamily: "var(--font-mono)",
  },
  ".cm-scroller": {
    overflow: "auto",
    lineHeight: "1.6",
    fontFamily: "var(--font-mono)",
  },
  ".cm-content": {
    padding: "14px 12px 48px 0",
    caretColor: "var(--accent)",
  },
  ".cm-gutters": {
    backgroundColor: "var(--surface)",
    color: "var(--muted)",
    borderRight: "1px solid var(--border)",
    paddingRight: "4px",
  },
  ".cm-activeLine": {
    backgroundColor: "var(--editor-active-line)",
  },
  ".cm-activeLineGutter": {
    backgroundColor: "var(--editor-active-line)",
    color: "var(--text)",
  },
  ".cm-selectionBackground, ::selection": {
    backgroundColor: "var(--editor-selection) !important",
  },
  ".cm-cursor": {
    borderLeftColor: "var(--accent)",
  },
});

export interface EditorController {
  getValue(): string;
  setValue(text: string): void;
  setDiagnostics(items: DiagnosticItem[], activeEntryPath: string): void;
  jumpTo(line: number, col: number): void;
  focus(): void;
  destroy(): void;
}

export function createTypstEditor(
  parent: HTMLElement,
  initialContent: string,
  onChange: (value: string) => void,
): EditorController {
  // Mount inside ShadowRoot so style-mod uses adoptedStyleSheets under strict style-src 'self'.
  const shadowRoot = parent.attachShadow({ mode: "open" });
  const view = new EditorView({
    root: shadowRoot,
    parent: shadowRoot,
    state: EditorState.create({
      doc: initialContent,
      extensions: [
        lineNumbers(),
        highlightActiveLineGutter(),
        highlightActiveLine(),
        drawSelection(),
        history(),
        indentOnInput(),
        bracketMatching(),
        highlightSelectionMatches(),
        lintGutter(),
        EditorView.lineWrapping,
        keymap.of([
          indentWithTab,
          ...defaultKeymap,
          ...historyKeymap,
          ...searchKeymap,
        ]),
        typstLanguageExtension(),
        satzwerkTheme,
        EditorView.updateListener.of((update) => {
          if (
            update.docChanged &&
            !update.transactions.some((tr) => tr.annotation(externalUpdate))
          ) {
            onChange(update.state.doc.toString());
          }
        }),
      ],
    }),
  });

  function clampLineColOffset(line: number, col: number): number {
    const doc = view.state.doc;
    const safeLine = Math.max(1, Math.min(doc.lines, line));
    const lineInfo = doc.line(safeLine);
    const safeColOffset = Math.max(0, Math.min(lineInfo.length, col - 1));
    return lineInfo.from + safeColOffset;
  }

  return {
    getValue(): string {
      return view.state.doc.toString();
    },
    setValue(text: string): void {
      view.dispatch({
        changes: { from: 0, to: view.state.doc.length, insert: text },
        annotations: externalUpdate.of(true),
      });
    },
    setDiagnostics(items: DiagnosticItem[], activeEntryPath: string): void {
      const mapped: Diagnostic[] = [];
      for (const item of items) {
        if (!item.span) continue;
        if (item.span.path && item.span.path !== activeEntryPath) continue;
        const from = clampLineColOffset(
          item.span.start_line,
          item.span.start_col,
        );
        const rawTo = clampLineColOffset(item.span.end_line, item.span.end_col);
        const to = Math.max(from, rawTo);
        mapped.push({
          from,
          to: to === from && from < view.state.doc.length ? from + 1 : to,
          severity: item.severity === "error" ? "error" : "warning",
          message:
            item.hints.length > 0
              ? `${item.message} (${item.hints.join("; ")})`
              : item.message,
        });
      }
      view.dispatch(setDiagnostics(view.state, mapped));
    },
    jumpTo(line: number, col: number): void {
      const pos = clampLineColOffset(line, col);
      view.dispatch({
        selection: { anchor: pos },
        effects: EditorView.scrollIntoView(pos, { y: "center" }),
      });
      view.focus();
    },
    focus(): void {
      view.focus();
    },
    destroy(): void {
      view.destroy();
    },
  };
}

// frontend/src/editor/typst-lang.ts
// Lightweight offline CodeMirror 6 StreamLanguage highlighter for Typst markup and math.
// SPDX-License-Identifier: GPL-3.0-or-later

import {
  HighlightStyle,
  StreamLanguage,
  syntaxHighlighting,
} from "@codemirror/language";
import type { Extension } from "@codemirror/state";
import { tags } from "@lezer/highlight";

interface TypstState {
  inBlockComment: number;
  inMath: boolean;
  inRawBlock: boolean;
}

const KEYWORDS = new Set([
  "let",
  "set",
  "show",
  "import",
  "include",
  "if",
  "else",
  "for",
  "while",
  "in",
  "return",
  "break",
  "continue",
  "and",
  "or",
  "not",
  "true",
  "false",
  "none",
  "auto",
  "as",
  "context",
]);

export const typstStreamLanguage = StreamLanguage.define<TypstState>({
  name: "typst",
  startState(): TypstState {
    return {
      inBlockComment: 0,
      inMath: false,
      inRawBlock: false,
    };
  },
  token(stream, state): string | null {
    if (state.inRawBlock) {
      if (stream.match("```")) {
        state.inRawBlock = false;
        return "monospace";
      }
      stream.next();
      return "monospace";
    }

    if (state.inBlockComment > 0) {
      if (stream.match("/*")) {
        state.inBlockComment += 1;
      } else if (stream.match("*/")) {
        state.inBlockComment -= 1;
      } else {
        stream.next();
      }
      return "comment";
    }

    if (stream.match("//")) {
      stream.skipToEnd();
      return "comment";
    }

    if (stream.match("/*")) {
      state.inBlockComment = 1;
      return "comment";
    }

    if (stream.match("```")) {
      state.inRawBlock = true;
      return "monospace";
    }

    if (stream.match(/`[^`]*`/)) {
      return "monospace";
    }

    if (stream.match("$")) {
      state.inMath = !state.inMath;
      return "operatorKeyword";
    }

    if (stream.sol() && stream.match(/^=+\s.*/)) {
      return "heading";
    }

    if (stream.match(/"(?:\\.|[^"\\])*"/)) {
      return "string";
    }

    if (stream.match(/#([a-zA-Z_][a-zA-Z0-9_-]*)/)) {
      const name = stream.current().slice(1);
      return KEYWORDS.has(name) ? "keyword" : "variableName.function";
    }

    if (stream.match(/@[a-zA-Z_][a-zA-Z0-9_:-]*/)) {
      return "labelName";
    }

    if (stream.match(/<[a-zA-Z_][a-zA-Z0-9_:-]*>/)) {
      return "tagName";
    }

    if (stream.match(/\*[^*\n]+\*/)) {
      return "strong";
    }

    if (stream.match(/_[^_\n]+_/)) {
      return "emphasis";
    }

    if (
      stream.match(/\b\d+(?:\.\d+)?(?:pt|mm|cm|in|em|fr|deg|rad|%|s|ms)?\b/)
    ) {
      return "number";
    }

    if (stream.match(/[a-zA-Z_][a-zA-Z0-9_-]*/)) {
      const word = stream.current();
      if (state.inMath) return "variableName";
      return KEYWORDS.has(word) ? "keyword" : null;
    }

    stream.next();
    return state.inMath ? "atom" : null;
  },
  languageData: {
    commentTokens: { line: "//", block: { open: "/*", close: "*/" } },
  },
});

const typstHighlightStyle = HighlightStyle.define([
  { tag: tags.heading, color: "var(--syn-heading)", fontWeight: "700" },
  { tag: tags.keyword, color: "var(--syn-keyword)", fontWeight: "600" },
  { tag: tags.operatorKeyword, color: "var(--syn-math)", fontWeight: "600" },
  { tag: tags.function(tags.variableName), color: "var(--syn-fn)" },
  { tag: tags.string, color: "var(--syn-string)" },
  { tag: tags.comment, color: "var(--syn-comment)", fontStyle: "italic" },
  { tag: tags.number, color: "var(--syn-number)" },
  { tag: tags.monospace, color: "var(--syn-raw)" },
  { tag: tags.strong, fontWeight: "700" },
  { tag: tags.emphasis, fontStyle: "italic" },
  { tag: tags.labelName, color: "var(--syn-ref)" },
  { tag: tags.tagName, color: "var(--syn-ref)" },
  { tag: tags.atom, color: "var(--syn-math)" },
  { tag: tags.variableName, color: "var(--syn-math)" },
]);

export function typstLanguageExtension(): Extension {
  return [typstStreamLanguage, syntaxHighlighting(typstHighlightStyle)];
}

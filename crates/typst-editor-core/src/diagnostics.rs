// crates/typst-editor-core/src/diagnostics.rs
// Structured Typst compiler diagnostics with 1-based source spans for the editor UI.
// SPDX-License-Identifier: GPL-3.0-or-later

use serde::{Deserialize, Serialize};
use typst::diag::{Severity, SourceDiagnostic};
use typst::syntax::DiagSpanKind;
use typst::World;

/// Severity level of a compiler diagnostic.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum DiagnosticSeverity {
    /// Compilation error preventing clean output.
    Error,
    /// Non-fatal compiler warning.
    Warning,
}

/// 1-based human-readable source span suitable for CodeMirror 6 and diagnostics panels.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiagnosticSpan {
    /// Project-relative virtual file path (if known).
    pub path: String,
    /// 1-based starting line number.
    pub start_line: usize,
    /// 1-based starting character column number.
    pub start_col: usize,
    /// 1-based ending line number.
    pub end_line: usize,
    /// 1-based ending character column number.
    pub end_col: usize,
}

/// Serializable compiler error or warning returned across host boundaries.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiagnosticItem {
    /// Severity (`error` or `warning`).
    pub severity: DiagnosticSeverity,
    /// Human-readable message.
    pub message: String,
    /// Optional compiler hints.
    pub hints: Vec<String>,
    /// Optional source span where the issue originated.
    pub span: Option<DiagnosticSpan>,
}

/// Converts a slice of `typst::diag::SourceDiagnostic` into UI-friendly items.
pub fn convert_diagnostics(world: &dyn World, diags: &[SourceDiagnostic]) -> Vec<DiagnosticItem> {
    diags
        .iter()
        .map(|d| {
            let severity = match d.severity {
                Severity::Error => DiagnosticSeverity::Error,
                Severity::Warning => DiagnosticSeverity::Warning,
            };
            let span = match d.span.get() {
                DiagSpanKind::Detached => None,
                DiagSpanKind::Number { id, num, sub_range } => {
                    let source = world.source(id).ok();
                    source.and_then(|src| {
                        let range = src.range(num, sub_range)?;
                        span_from_range(id, &src, range)
                    })
                }
                DiagSpanKind::Range { id, range } => {
                    let source = world.source(id).ok();
                    source.and_then(|src| span_from_range(id, &src, range))
                }
            };

            DiagnosticItem {
                severity,
                message: d.message.to_string(),
                hints: d.hints.iter().map(|h| h.v.to_string()).collect(),
                span,
            }
        })
        .collect()
}

fn span_from_range(
    id: typst::syntax::FileId,
    src: &typst::syntax::Source,
    range: std::ops::Range<usize>,
) -> Option<DiagnosticSpan> {
    let lines = src.lines();
    let (start_line, start_col) = lines.byte_to_line_column(range.start)?;
    let (end_line, end_col) = lines.byte_to_line_column(range.end)?;
    let path = id.vpath().get_without_slash().to_string();
    Some(DiagnosticSpan {
        path,
        start_line: start_line + 1,
        start_col: start_col + 1,
        end_line: end_line + 1,
        end_col: end_col + 1,
    })
}

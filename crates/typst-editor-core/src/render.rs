// crates/typst-editor-core/src/render.rs
// Preview page metadata, compile snapshots, and bounded HiDPI PNG rasterization.
// SPDX-License-Identifier: GPL-3.0-or-later

use serde::{Deserialize, Serialize};
use typst::utils::Scalar;
use typst_layout::PagedDocument;
use typst_render::RenderOptions;

use crate::diagnostics::DiagnosticItem;
use crate::limits::ResourceLimits;
use crate::CoreError;

/// Dimensions of a single compiled Typst page in typographic points (`1 pt = 1/72 in`).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct PageMeta {
    /// Zero-based page index.
    pub page_index: usize,
    /// Page width in points.
    pub width_pt: f64,
    /// Page height in points.
    pub height_pt: f64,
}

/// Summary emitted after a background Typst compile finishes.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CompileSnapshot {
    /// Monotonically increasing edit generation ID.
    pub generation: u64,
    /// True if compilation succeeded without errors.
    pub ok: bool,
    /// Page metadata for rendering viewport placeholders.
    pub pages: Vec<PageMeta>,
    /// Compiler errors and warnings with 1-based spans.
    pub diagnostics: Vec<DiagnosticItem>,
    /// Wall-clock compile duration in milliseconds.
    pub compile_ms: u64,
    /// Whether page count was truncated to `ResourceLimits::max_pages_preview`.
    pub truncated: bool,
}

/// Extracts bounded page metadata from a compiled `PagedDocument`.
pub fn extract_page_meta(doc: &PagedDocument, limits: &ResourceLimits) -> (Vec<PageMeta>, bool) {
    let all_pages = doc.pages();
    let total = all_pages.len();
    let cap = total.min(limits.max_pages_preview);
    let pages = all_pages[..cap]
        .iter()
        .enumerate()
        .map(|(page_index, page)| {
            let size = page.frame.size();
            PageMeta {
                page_index,
                width_pt: size.x.to_pt(),
                height_pt: size.y.to_pt(),
            }
        })
        .collect();
    (pages, total > cap)
}

/// Rasterizes a single compiled page into PNG bytes at a clamped DPI with pixel bounds.
pub fn render_page_png(
    doc: &PagedDocument,
    page_index: usize,
    dpi: f32,
    limits: &ResourceLimits,
) -> Result<Vec<u8>, CoreError> {
    if page_index >= limits.max_pages_preview {
        return Err(CoreError::ResourceLimit(format!(
            "page index {page_index} exceeds preview limit ({})",
            limits.max_pages_preview
        )));
    }
    let page = doc
        .pages()
        .get(page_index)
        .ok_or_else(|| CoreError::NotFound(format!("page {page_index}")))?;
    let clamped = limits.clamp_dpi(dpi);
    let scale = f64::from(clamped) / 72.0;

    let size = page.frame.size();
    let w_pt = size.x.to_pt();
    let h_pt = size.y.to_pt();
    if !w_pt.is_finite() || !h_pt.is_finite() || w_pt <= 0.0 || h_pt <= 0.0 {
        return Err(CoreError::ResourceLimit(format!(
            "page {page_index} has invalid dimensions ({w_pt} x {h_pt} pt)"
        )));
    }

    let px_w = (w_pt * scale).ceil();
    let px_h = (h_pt * scale).ceil();
    let max_dim = f64::from(limits.max_pixel_dimension);
    if !px_w.is_finite() || !px_h.is_finite() || px_w > max_dim || px_h > max_dim {
        return Err(CoreError::ResourceLimit(format!(
            "page {page_index} raster size ({px_w} x {px_h} px) exceeds max dimension ({} px)",
            limits.max_pixel_dimension
        )));
    }

    let total_px = (px_w as u64).saturating_mul(px_h as u64);
    if total_px > limits.max_total_pixels {
        return Err(CoreError::ResourceLimit(format!(
            "page {page_index} total pixels ({total_px}) exceeds limit ({})",
            limits.max_total_pixels
        )));
    }

    let opts = RenderOptions {
        pixel_per_pt: Scalar::new(scale),
        render_bleed: false,
    };
    let pixmap = typst_render::render(page, &opts);
    pixmap
        .encode_png()
        .map_err(|err| CoreError::Render(format!("PNG encode failed: {err}")))
}

// crates/typst-editor-core/src/limits.rs
// Resource bounds protecting compile, render, and VFS operations from DoS exhaustion.
// SPDX-License-Identifier: GPL-3.0-or-later

/// Configurable resource limits enforced across VFS, rendering, and caching boundaries.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct ResourceLimits {
    /// Maximum size in bytes of any single source or asset file read from disk.
    pub max_file_bytes: u64,
    /// Maximum number of preview pages exposed per compiled document.
    pub max_pages_preview: usize,
    /// Minimum allowed preview rasterization DPI.
    pub min_dpi: f32,
    /// Maximum allowed preview rasterization DPI.
    pub max_dpi: f32,
    /// Maximum rasterized page width or height in pixels before refusing render.
    pub max_pixel_dimension: u32,
    /// Maximum total rasterized pixel count (`width_px * height_px`) per page.
    pub max_total_pixels: u64,
    /// `comemo` eviction age threshold applied after each compile cycle.
    pub comemo_evict_age: usize,
    /// Maximum number of rendered PNG page tiles retained in memory.
    pub max_cached_tiles: usize,
    /// Maximum total encoded PNG bytes retained in the tile cache.
    pub max_tile_cache_bytes: usize,
    /// Soft compile watchdog timeout in milliseconds before detaching a stalled run.
    pub compile_timeout_ms: u64,
    /// Whether `.wasm` files may be loaded from project/overlay for Typst plugins.
    pub allow_wasm_plugins: bool,
}

impl Default for ResourceLimits {
    fn default() -> Self {
        Self {
            max_file_bytes: 16 * 1024 * 1024,
            max_pages_preview: 200,
            min_dpi: 72.0,
            max_dpi: 288.0,
            max_pixel_dimension: 8_192,
            max_total_pixels: 33_554_432,
            comemo_evict_age: 10,
            max_cached_tiles: 64,
            max_tile_cache_bytes: 64 * 1024 * 1024,
            compile_timeout_ms: 15_000,
            allow_wasm_plugins: false,
        }
    }
}

impl ResourceLimits {
    /// Clamps a requested preview DPI into the safe configured range.
    pub fn clamp_dpi(&self, dpi: f32) -> f32 {
        if !dpi.is_finite() {
            return 144.0_f32.clamp(self.min_dpi, self.max_dpi);
        }
        dpi.clamp(self.min_dpi, self.max_dpi)
    }
}

// crates/typst-editor-core/src/fonts.rs
// Offline font store combining Typst embedded fonts and lazy OS system fonts.
// SPDX-License-Identifier: GPL-3.0-or-later

use std::sync::OnceLock;

use typst::text::{Font, FontBook};
use typst::utils::LazyHash;
use typst_kit::fonts::FontStore as KitFontStore;

/// Cached font book and lazy font slots shared across compilations.
pub struct FontStore {
    inner: KitFontStore,
}

impl std::fmt::Debug for FontStore {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("FontStore").finish_non_exhaustive()
    }
}

impl FontStore {
    /// Discovers embedded fallback fonts and OS system fonts once for the worker.
    pub fn load_default() -> Self {
        let mut inner = KitFontStore::new();
        inner.extend(typst_kit::fonts::embedded());
        inner.extend(typst_kit::fonts::system());
        Self { inner }
    }

    /// Returns the hashed `FontBook` required by `typst::World`.
    pub fn book(&self) -> &LazyHash<FontBook> {
        self.inner.book()
    }

    /// Lazily resolves a font by slot index.
    pub fn font(&self, index: usize) -> Option<Font> {
        self.inner.font(index)
    }

    /// Accesses a process-wide cached `FontStore` so repeated compilations and tests stay fast.
    pub fn global() -> &'static FontStore {
        static STORE: OnceLock<FontStore> = OnceLock::new();
        STORE.get_or_init(FontStore::load_default)
    }
}

// crates/typst-editor-core/src/world.rs
// Offline-only typst::World backed by BufferOverlay and canonicalized ProjectRoot VFS.
// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};
use std::time::{SystemTime, UNIX_EPOCH};

use typst::diag::{FileError, FileResult, PackageError};
use typst::foundations::{Bytes, Datetime, Duration};
use typst::syntax::{FileId, RootedPath, Source, VirtualPath, VirtualRoot};
use typst::text::{Font, FontBook};
use typst::utils::LazyHash;
use typst::{LibraryExt, World};

use crate::fonts::FontStore;
use crate::limits::ResourceLimits;
use crate::overlay::BufferOverlay;
use crate::vfs::{normalize_relative_path, ProjectRoot};
use crate::CoreError;

/// Offline-only `typst::World` implementation used for single compilation snapshots.
pub struct EditorWorld<'a> {
    main: FileId,
    project_root: Option<&'a ProjectRoot>,
    overlay: &'a BufferOverlay,
    fonts: &'a FontStore,
    limits: ResourceLimits,
    sources: Mutex<HashMap<FileId, Source>>,
    files: Mutex<HashMap<FileId, Bytes>>,
}

impl std::fmt::Debug for EditorWorld<'_> {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("EditorWorld")
            .field("main", &self.main)
            .field("has_project_root", &self.project_root.is_some())
            .finish()
    }
}

impl<'a> EditorWorld<'a> {
    /// Constructs a new world snapshot rooted at `entry_rel`.
    pub fn new(
        entry_rel: &str,
        project_root: Option<&'a ProjectRoot>,
        overlay: &'a BufferOverlay,
        fonts: &'a FontStore,
        limits: ResourceLimits,
    ) -> Result<Self, CoreError> {
        let norm = normalize_relative_path(entry_rel)?;
        let vpath = VirtualPath::new(&norm)
            .map_err(|err| CoreError::ForbiddenPath(format!("invalid virtual path: {err}")))?;
        let main = RootedPath::new(VirtualRoot::Project, vpath).intern();
        Ok(Self {
            main,
            project_root,
            overlay,
            fonts,
            limits,
            sources: Mutex::new(HashMap::new()),
            files: Mutex::new(HashMap::new()),
        })
    }

    fn resolve_rel(id: FileId) -> FileResult<String> {
        if let VirtualRoot::Package(pkg) = id.root() {
            return Err(FileError::Package(PackageError::Other(Some(
                format!("offline-only mode: package {pkg} is not available without local cache")
                    .into(),
            ))));
        }
        let raw = id.vpath().get_without_slash();
        normalize_relative_path(raw).map_err(|_| FileError::AccessDenied)
    }

    fn load_bytes(&self, id: FileId) -> FileResult<Vec<u8>> {
        let rel = Self::resolve_rel(id)?;
        if !self.limits.allow_wasm_plugins && rel.to_ascii_lowercase().ends_with(".wasm") {
            return Err(FileError::AccessDenied);
        }
        if let Some(text) = self.overlay.get(&rel) {
            return Ok(text.as_bytes().to_vec());
        }
        let display = PathBuf::from(id.vpath().get_without_slash());
        let root = self
            .project_root
            .ok_or_else(|| FileError::NotFound(display.clone()))?;
        root.read_bytes(&rel, self.limits.max_file_bytes)
            .map_err(|err| match err {
                CoreError::NotFound(_) => FileError::NotFound(display),
                CoreError::ForbiddenPath(_) | CoreError::ContainsNul | CoreError::EmptyPath => {
                    FileError::AccessDenied
                }
                CoreError::ResourceLimit(msg) | CoreError::Io(msg) | CoreError::Render(msg) => {
                    FileError::Other(Some(msg.into()))
                }
            })
    }
}

impl World for EditorWorld<'_> {
    fn library(&self) -> &LazyHash<typst::Library> {
        static LIB: OnceLock<LazyHash<typst::Library>> = OnceLock::new();
        LIB.get_or_init(|| LazyHash::new(typst::Library::default()))
    }

    fn book(&self) -> &LazyHash<FontBook> {
        self.fonts.book()
    }

    fn main(&self) -> FileId {
        self.main
    }

    fn source(&self, id: FileId) -> FileResult<Source> {
        if let Ok(cache) = self.sources.lock() {
            if let Some(src) = cache.get(&id) {
                return Ok(src.clone());
            }
        }
        let bytes = self.load_bytes(id)?;
        let text = String::from_utf8(bytes).map_err(|_| FileError::InvalidUtf8)?;
        let src = Source::new(id, text);
        if let Ok(mut cache) = self.sources.lock() {
            cache.insert(id, src.clone());
        }
        Ok(src)
    }

    fn file(&self, id: FileId) -> FileResult<Bytes> {
        if let Ok(cache) = self.files.lock() {
            if let Some(data) = cache.get(&id) {
                return Ok(data.clone());
            }
        }
        let bytes = Bytes::new(self.load_bytes(id)?);
        if let Ok(mut cache) = self.files.lock() {
            cache.insert(id, bytes.clone());
        }
        Ok(bytes)
    }

    fn font(&self, index: usize) -> Option<Font> {
        self.fonts.font(index)
    }

    fn today(&self, offset: Option<Duration>) -> Option<Datetime> {
        let secs = SystemTime::now().duration_since(UNIX_EPOCH).ok()?.as_secs() as i64;
        let offset_secs = offset.map(|d| d.seconds().round() as i64).unwrap_or(0);
        let adjusted = secs.checked_add(offset_secs)?;
        let days = adjusted.div_euclid(86_400);
        let (year, month, day) = civil_from_days(days);
        Datetime::from_ymd(year, month, day)
    }
}

/// Howard Hinnant's civil-from-days conversion (days since 1970-01-01 to Y-M-D).
fn civil_from_days(days_since_epoch: i64) -> (i32, u8, u8) {
    let z = days_since_epoch + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u64;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let y = yoe as i64 + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = y + if m <= 2 { 1 } else { 0 };
    (year as i32, m as u8, d as u8)
}

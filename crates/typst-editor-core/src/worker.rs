// crates/typst-editor-core/src/worker.rs
// Dedicated background compile/render worker with job coalescing and bounded tile cache.
// SPDX-License-Identifier: GPL-3.0-or-later

use std::collections::{HashMap, VecDeque};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::{mpsc, Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

use typst_layout::PagedDocument;

use crate::diagnostics::{convert_diagnostics, DiagnosticItem, DiagnosticSeverity};
use crate::fonts::FontStore;
use crate::limits::ResourceLimits;
use crate::overlay::BufferOverlay;
use crate::render::{extract_page_meta, render_page_png, CompileSnapshot};
use crate::vfs::ProjectRoot;
use crate::world::EditorWorld;
use crate::CoreError;

const MAX_STALLED_COMPILES: usize = 2;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum CompileStatus {
    Running,
    TimedOut,
}

#[derive(Debug, Default)]
struct WatchdogState {
    stalled: usize,
    next_run_id: u64,
    active: HashMap<u64, CompileStatus>,
}

impl WatchdogState {
    fn is_timed_out(&self, run_id: u64) -> bool {
        !matches!(self.active.get(&run_id), Some(CompileStatus::Running))
    }
}

/// Request payload dispatched when the user opens a file or edits the active buffer.
#[derive(Debug, Clone)]
pub struct CompileJob {
    /// Monotonically increasing generation ID.
    pub generation: u64,
    /// Optional canonicalized project root for resolving relative assets/imports.
    pub project_root: Option<ProjectRoot>,
    /// Project-relative virtual path of the entry `.typ` file.
    pub entry_rel: String,
    /// Current unsaved buffer contents.
    pub content: String,
}

#[derive(Debug)]
struct RenderState {
    generation: u64,
    document: Option<Arc<PagedDocument>>,
    tile_cache: HashMap<(u64, usize, u16), Vec<u8>>,
    tile_order: VecDeque<(u64, usize, u16)>,
    tile_cache_bytes: usize,
}

/// Callback invoked off the UI thread whenever a compilation snapshot completes.
pub type SnapshotCallback = Arc<dyn Fn(CompileSnapshot) + Send + Sync>;

/// Cheap, cloneable handle for scheduling asynchronous compiles and fetching cached PNG tiles.
#[derive(Clone)]
pub struct WorkerHandle {
    tx: mpsc::Sender<CompileJob>,
    state: Arc<Mutex<RenderState>>,
    limits: ResourceLimits,
}

impl std::fmt::Debug for WorkerHandle {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("WorkerHandle")
            .field("limits", &self.limits)
            .finish()
    }
}

impl WorkerHandle {
    /// Enqueues a compile job without blocking the UI thread.
    pub fn schedule_compile(&self, job: CompileJob) -> Result<(), CoreError> {
        self.tx
            .send(job)
            .map_err(|_| CoreError::Io("compile worker channel closed".to_string()))
    }

    /// Renders (or serves from bounded cache) a PNG tile for `(generation, page_index, dpi)`.
    pub fn render_page_png(
        &self,
        generation: u64,
        page_index: usize,
        dpi: u16,
    ) -> Result<Vec<u8>, CoreError> {
        if page_index >= self.limits.max_pages_preview {
            return Err(CoreError::ResourceLimit(format!(
                "page index {page_index} exceeds preview limit ({})",
                self.limits.max_pages_preview
            )));
        }

        let clamped_dpi = self.limits.clamp_dpi(f32::from(dpi)).round() as u16;
        let cache_key = (generation, page_index, clamped_dpi);

        let doc = {
            let guard = self
                .state
                .lock()
                .map_err(|_| CoreError::Io("render state mutex poisoned".to_string()))?;
            if let Some(cached) = guard.tile_cache.get(&cache_key) {
                return Ok(cached.clone());
            }
            if guard.generation != generation {
                return Err(CoreError::NotFound(format!(
                    "stale generation {generation} (active {})",
                    guard.generation
                )));
            }
            guard
                .document
                .clone()
                .ok_or_else(|| CoreError::NotFound("no compiled document available".to_string()))?
        };

        let png = render_page_png(&doc, page_index, f32::from(clamped_dpi), &self.limits)?;

        if png.len() <= self.limits.max_tile_cache_bytes {
            if let Ok(mut guard) = self.state.lock() {
                if guard.generation == generation && !guard.tile_cache.contains_key(&cache_key) {
                    while guard.tile_order.len() >= self.limits.max_cached_tiles
                        || guard.tile_cache_bytes.saturating_add(png.len())
                            > self.limits.max_tile_cache_bytes
                    {
                        let Some(oldest) = guard.tile_order.pop_front() else {
                            break;
                        };
                        if let Some(removed) = guard.tile_cache.remove(&oldest) {
                            guard.tile_cache_bytes =
                                guard.tile_cache_bytes.saturating_sub(removed.len());
                        }
                    }
                    guard.tile_cache_bytes = guard.tile_cache_bytes.saturating_add(png.len());
                    guard.tile_cache.insert(cache_key, png.clone());
                    guard.tile_order.push_back(cache_key);
                }
            }
        }

        Ok(png)
    }
}

fn error_snapshot(generation: u64, message: String, compile_ms: u64) -> CompileSnapshot {
    CompileSnapshot {
        generation,
        ok: false,
        pages: Vec::new(),
        diagnostics: vec![DiagnosticItem {
            severity: DiagnosticSeverity::Error,
            message,
            hints: Vec::new(),
            span: None,
        }],
        compile_ms,
        truncated: false,
    }
}

/// Spawns a dedicated background thread compiling Typst documents without blocking the UI.
pub fn spawn_compile_worker(
    limits: ResourceLimits,
    on_snapshot: SnapshotCallback,
) -> Result<WorkerHandle, CoreError> {
    let (tx, rx) = mpsc::channel::<CompileJob>();
    let state = Arc::new(Mutex::new(RenderState {
        generation: 0,
        document: None,
        tile_cache: HashMap::new(),
        tile_order: VecDeque::new(),
        tile_cache_bytes: 0,
    }));
    let worker_state = Arc::clone(&state);
    let watchdog = Arc::new(Mutex::new(WatchdogState::default()));

    thread::Builder::new()
        .name("satzwerk-typst-worker".to_string())
        .spawn(move || {
            let fonts = FontStore::global();
            while let Ok(first) = rx.recv() {
                // Coalesce bursts of keystrokes: compile only the newest queued generation.
                let mut job = first;
                while let Ok(newer) = rx.try_recv() {
                    if newer.generation >= job.generation {
                        job = newer;
                    }
                }

                let start = Instant::now();
                let run_id = match watchdog.lock() {
                    Ok(mut w) => {
                        if w.stalled >= MAX_STALLED_COMPILES {
                            on_snapshot(error_snapshot(
                                job.generation,
                                "Compiler quarantined after repeated timeouts; restart Satzwerk before opening untrusted documents".to_string(),
                                start.elapsed().as_millis() as u64,
                            ));
                            continue;
                        }
                        w.next_run_id = w.next_run_id.wrapping_add(1);
                        let id = w.next_run_id;
                        w.active.insert(id, CompileStatus::Running);
                        id
                    }
                    Err(_) => {
                        on_snapshot(error_snapshot(
                            job.generation,
                            "Compiler watchdog mutex poisoned".to_string(),
                            start.elapsed().as_millis() as u64,
                        ));
                        continue;
                    }
                };

                let state_for_thread = Arc::clone(&worker_state);
                let watchdog_for_thread = Arc::clone(&watchdog);
                let job_for_thread = job.clone();
                let (res_tx, res_rx) = mpsc::channel();

                let spawn_res = thread::Builder::new()
                    .name("satzwerk-typst-compile".to_string())
                    .spawn(move || {
                        let outcome = catch_unwind(AssertUnwindSafe(|| {
                            run_single_compile(
                                &job_for_thread,
                                fonts,
                                limits,
                                &state_for_thread,
                                &watchdog_for_thread,
                                run_id,
                            )
                        }));
                        if let Ok(mut w) = watchdog_for_thread.lock() {
                            if w.active.remove(&run_id) == Some(CompileStatus::TimedOut) {
                                w.stalled = w.stalled.saturating_sub(1);
                            }
                        }
                        let _ = res_tx.send(outcome);
                    });

                if let Err(err) = spawn_res {
                    if let Ok(mut w) = watchdog.lock() {
                        w.active.remove(&run_id);
                    }
                    on_snapshot(error_snapshot(
                        job.generation,
                        format!("Failed to spawn compile thread: {err}"),
                        start.elapsed().as_millis() as u64,
                    ));
                    continue;
                }

                let timeout = Duration::from_millis(limits.compile_timeout_ms);
                let snapshot = match res_rx.recv_timeout(timeout) {
                    Ok(Ok(snap)) => snap,
                    Ok(Err(_)) => error_snapshot(
                        job.generation,
                        "Typst compiler panicked while compiling document (recovered safely)"
                            .to_string(),
                        start.elapsed().as_millis() as u64,
                    ),
                    Err(mpsc::RecvTimeoutError::Timeout) => {
                        let marked_timed_out = match watchdog.lock() {
                            Ok(mut w) => match w.active.get_mut(&run_id) {
                                Some(status) if *status == CompileStatus::Running => {
                                    *status = CompileStatus::TimedOut;
                                    w.stalled = w.stalled.saturating_add(1);
                                    true
                                }
                                _ => false,
                            },
                            Err(_) => true,
                        };
                        if marked_timed_out {
                            error_snapshot(
                                job.generation,
                                format!(
                                    "Compilation timed out after {} ms and was detached",
                                    limits.compile_timeout_ms
                                ),
                                start.elapsed().as_millis() as u64,
                            )
                        } else {
                            // Compile thread finished and removed run_id right at the boundary.
                            match res_rx.recv() {
                                Ok(Ok(snap)) => snap,
                                Ok(Err(_)) => error_snapshot(
                                    job.generation,
                                    "Typst compiler panicked while compiling document (recovered safely)"
                                        .to_string(),
                                    start.elapsed().as_millis() as u64,
                                ),
                                Err(_) => error_snapshot(
                                    job.generation,
                                    "Compile thread exited unexpectedly".to_string(),
                                    start.elapsed().as_millis() as u64,
                                ),
                            }
                        }
                    }
                    Err(mpsc::RecvTimeoutError::Disconnected) => error_snapshot(
                        job.generation,
                        "Compile thread exited unexpectedly".to_string(),
                        start.elapsed().as_millis() as u64,
                    ),
                };

                on_snapshot(snapshot);
            }
        })
        .map_err(|err| CoreError::Io(format!("failed to spawn compile worker: {err}")))?;

    Ok(WorkerHandle { tx, state, limits })
}

fn run_single_compile(
    job: &CompileJob,
    fonts: &FontStore,
    limits: ResourceLimits,
    state: &Arc<Mutex<RenderState>>,
    watchdog: &Arc<Mutex<WatchdogState>>,
    run_id: u64,
) -> CompileSnapshot {
    let start = Instant::now();
    if job.content.len() as u64 > limits.max_file_bytes {
        return error_snapshot(
            job.generation,
            format!(
                "buffer exceeds maximum size ({} > {} bytes)",
                job.content.len(),
                limits.max_file_bytes
            ),
            start.elapsed().as_millis() as u64,
        );
    }

    let mut overlay = BufferOverlay::new();
    if let Err(err) = overlay.set(&job.entry_rel, job.content.clone()) {
        return error_snapshot(
            job.generation,
            err.to_string(),
            start.elapsed().as_millis() as u64,
        );
    }

    let world = match EditorWorld::new(
        &job.entry_rel,
        job.project_root.as_ref(),
        &overlay,
        fonts,
        limits,
    ) {
        Ok(w) => w,
        Err(err) => {
            return error_snapshot(
                job.generation,
                err.to_string(),
                start.elapsed().as_millis() as u64,
            );
        }
    };

    let warned = typst::compile::<PagedDocument>(&world);
    let mut all_diags = convert_diagnostics(&world, &warned.warnings);
    let compile_ms = start.elapsed().as_millis() as u64;

    let snapshot = match warned.output {
        Ok(doc) => {
            let (pages, truncated) = extract_page_meta(&doc, &limits);
            let is_cancelled = watchdog
                .lock()
                .map(|w| w.is_timed_out(run_id))
                .unwrap_or(true);
            if !is_cancelled {
                if let Ok(mut guard) = state.lock() {
                    if job.generation >= guard.generation {
                        guard.generation = job.generation;
                        guard.document = Some(Arc::new(doc));
                        guard.tile_cache.clear();
                        guard.tile_order.clear();
                        guard.tile_cache_bytes = 0;
                    }
                }
            }
            CompileSnapshot {
                generation: job.generation,
                ok: true,
                pages,
                diagnostics: all_diags,
                compile_ms,
                truncated,
            }
        }
        Err(errors) => {
            all_diags.extend(convert_diagnostics(&world, &errors));
            CompileSnapshot {
                generation: job.generation,
                ok: false,
                pages: Vec::new(),
                diagnostics: all_diags,
                compile_ms,
                truncated: false,
            }
        }
    };

    comemo::evict(limits.comemo_evict_age);
    snapshot
}

/// Synchronous helper used primarily by unit/integration tests and deterministic benchmarks.
pub fn compile_in_memory(
    entry_rel: &str,
    content: &str,
    project_root: Option<&ProjectRoot>,
    limits: ResourceLimits,
) -> Result<(PagedDocument, Vec<DiagnosticItem>), (Vec<DiagnosticItem>, CoreError)> {
    if content.len() as u64 > limits.max_file_bytes {
        return Err((
            Vec::new(),
            CoreError::ResourceLimit(format!(
                "buffer exceeds maximum size ({} > {} bytes)",
                content.len(),
                limits.max_file_bytes
            )),
        ));
    }
    let mut overlay = BufferOverlay::new();
    overlay
        .set(entry_rel, content.to_string())
        .map_err(|err| (Vec::new(), err))?;
    let fonts = FontStore::global();
    let world = EditorWorld::new(entry_rel, project_root, &overlay, fonts, limits)
        .map_err(|err| (Vec::new(), err))?;
    let warned = typst::compile::<PagedDocument>(&world);
    let mut diags = convert_diagnostics(&world, &warned.warnings);
    match warned.output {
        Ok(doc) => Ok((doc, diags)),
        Err(errors) => {
            diags.extend(convert_diagnostics(&world, &errors));
            Err((diags, CoreError::Render("compilation failed".to_string())))
        }
    }
}

// crates/typst-editor-core/tests/core_pipeline.rs
// Integration tests for Typst compilation, PNG rendering, diagnostics, and VFS isolation.
// SPDX-License-Identifier: GPL-3.0-or-later

#![allow(clippy::expect_used)]

use std::fs;
use std::sync::{mpsc, Arc};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use typst_editor_core::{
    compile_in_memory, render_page_png, spawn_compile_worker, CompileJob, CoreError, ProjectRoot,
    ResourceLimits, STARTER_TYPST_DOCUMENT,
};

fn make_temp_dir(label: &str) -> std::path::PathBuf {
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let dir = std::env::temp_dir().join(format!("satzwerk-{label}-{nanos}"));
    fs::create_dir_all(&dir).expect("create temp dir");
    dir
}

#[test]
fn starter_document_compiles_and_renders_valid_png() {
    let limits = ResourceLimits::default();
    let (doc, _warnings) = compile_in_memory("main.typ", STARTER_TYPST_DOCUMENT, None, limits)
        .expect("starter document must compile");
    assert!(!doc.pages().is_empty(), "expected at least one page");

    let png = render_page_png(&doc, 0, 144.0, &limits).expect("render page 0 to PNG");
    assert!(png.len() > 100, "PNG output unexpectedly tiny");
    assert_eq!(&png[..8], b"\x89PNG\r\n\x1a\n", "missing PNG magic header");
}

#[test]
fn invalid_typst_syntax_returns_span_diagnostic() {
    let limits = ResourceLimits::default();
    let err = compile_in_memory("broken.typ", "= Hello\n\n#unknown_fn(1, 2)\n", None, limits)
        .expect_err("expected compile error");
    assert!(!err.0.is_empty(), "expected structured diagnostics");
    let first = &err.0[0];
    let span = first.span.as_ref().expect("expected source span");
    assert_eq!(span.start_line, 3);
}

#[test]
fn vfs_jail_blocks_parent_traversal_and_allows_local_reads() {
    let parent = make_temp_dir("vfs-jail");
    let project = parent.join("project");
    fs::create_dir_all(&project).expect("create project dir");
    fs::write(parent.join("secret.txt"), "TOP_SECRET").expect("write outside file");
    fs::write(project.join("note.txt"), "ALLOWED_LOCAL").expect("write inside file");

    let root = ProjectRoot::from_dir(&project).expect("open project root");
    let limits = ResourceLimits::default();

    // Outside traversal must fail closed.
    let escape = compile_in_memory("main.typ", r#"#read("../secret.txt")"#, Some(&root), limits);
    assert!(escape.is_err(), "expected traversal read to fail closed");

    // Inside project read must succeed.
    let allowed = compile_in_memory("main.typ", r#"#read("note.txt")"#, Some(&root), limits);
    assert!(allowed.is_ok(), "expected local read inside project root");

    let _ = fs::remove_dir_all(&parent);
}

#[test]
fn offline_package_import_is_rejected() {
    let limits = ResourceLimits::default();
    let res = compile_in_memory(
        "main.typ",
        r#"#import "@preview/example:0.1.0": foo"#,
        None,
        limits,
    );
    assert!(res.is_err(), "expected @preview import to fail offline");
}

#[test]
fn oversized_page_dimensions_are_rejected_before_raster() {
    let limits = ResourceLimits::default();
    let (doc, _) = compile_in_memory(
        "huge.typ",
        "#set page(width: 100000pt, height: 100000pt)\nHi",
        None,
        limits,
    )
    .expect("document should compile");
    let err = render_page_png(&doc, 0, 72.0, &limits).expect_err("must reject huge raster");
    assert!(matches!(err, CoreError::ResourceLimit(_)));
}

#[test]
fn page_index_exceeding_max_pages_preview_is_rejected() {
    let limits = ResourceLimits {
        max_pages_preview: 1,
        ..Default::default()
    };
    let (doc, _) = compile_in_memory("pages.typ", "Page 1\n#pagebreak()\nPage 2", None, limits)
        .expect("document should compile");
    let err = render_page_png(&doc, 1, 72.0, &limits).expect_err("must cap page index");
    assert!(matches!(err, CoreError::ResourceLimit(_)));
}

#[test]
fn oversized_file_read_is_rejected() {
    let dir = make_temp_dir("oversized-file");
    fs::write(dir.join("big.txt"), vec![b'a'; 128]).expect("write big file");
    let root = ProjectRoot::from_dir(&dir).expect("open root");
    let err = root
        .read_bytes("big.txt", 64)
        .expect_err("must reject oversized file");
    assert!(matches!(err, CoreError::ResourceLimit(_)));
    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn wasm_plugin_file_read_is_denied_by_default() {
    let dir = make_temp_dir("wasm-deny");
    fs::write(dir.join("evil.wasm"), b"\0asm\x01\0\0\0").expect("write fake wasm");
    let root = ProjectRoot::from_dir(&dir).expect("open root");
    let limits = ResourceLimits::default();
    let res = compile_in_memory("main.typ", r#"#read("evil.wasm")"#, Some(&root), limits);
    assert!(res.is_err(), "expected .wasm read to be denied by default");
    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn symlink_escape_outside_project_root_is_blocked() {
    let parent = make_temp_dir("symlink-escape");
    let project = parent.join("project");
    fs::create_dir_all(&project).expect("create project dir");
    let secret = parent.join("secret.txt");
    fs::write(&secret, "TOP_SECRET").expect("write secret");
    let link = project.join("link.txt");

    #[cfg(unix)]
    let link_res = std::os::unix::fs::symlink(&secret, &link);
    #[cfg(windows)]
    let link_res = std::os::windows::fs::symlink_file(&secret, &link);

    if let Err(err) = link_res {
        assert_eq!(
            err.kind(),
            std::io::ErrorKind::PermissionDenied,
            "unexpected symlink error: {err}"
        );
        let _ = fs::remove_dir_all(&parent);
        return;
    }

    let root = ProjectRoot::from_dir(&project).expect("open root");
    let limits = ResourceLimits::default();
    let err = root
        .read_bytes("link.txt", limits.max_file_bytes)
        .expect_err("symlink escape must be blocked");
    assert!(matches!(err, CoreError::ForbiddenPath(_)));
    let _ = fs::remove_dir_all(&parent);
}

#[test]
fn worker_recovers_and_compiles_starter_document() {
    let limits = ResourceLimits::default();
    let (tx, rx) = mpsc::channel();
    let worker = spawn_compile_worker(
        limits,
        Arc::new(move |snapshot| {
            let _ = tx.send(snapshot);
        }),
    )
    .expect("spawn compile worker");
    worker
        .schedule_compile(CompileJob {
            generation: 1,
            project_root: None,
            entry_rel: "main.typ".to_string(),
            content: STARTER_TYPST_DOCUMENT.to_string(),
        })
        .expect("schedule job");
    let snapshot = rx
        .recv_timeout(Duration::from_secs(15))
        .expect("receive snapshot");
    assert!(snapshot.ok, "expected ok snapshot, got {snapshot:?}");
    assert_eq!(snapshot.generation, 1);
}

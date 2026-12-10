//! Every example that parses and type checks must also lower to verified SSA.
//!
//! This is the M4 guard: the SSA builder performs dominator/phi construction
//! over real MIR, not only hand-built unit fixtures. Examples that already
//! fail parsing or type checking (historical fixtures) are skipped, so a new
//! pre-existing failure cannot silently shrink coverage below the expected
//! count.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use x_base::FileId;
use x_driver::{DiskModuleLoader, Session};

fn stdlib_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../library/stdlib")
}

fn examples_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../examples")
}

fn collect_x_files(directory: &Path, out: &mut Vec<PathBuf>) {
    let Ok(entries) = std::fs::read_dir(directory) else {
        return;
    };
    for entry in entries.flatten() {
        let path = entry.path();
        if path.is_dir() {
            collect_x_files(&path, out);
        } else if path.extension().is_some_and(|extension| extension == "x") {
            out.push(path);
        }
    }
}

#[test]
fn every_type_checking_example_lowers_to_verified_ssa() {
    let mut files = Vec::new();
    collect_x_files(&examples_dir(), &mut files);
    files.sort();
    assert!(
        !files.is_empty(),
        "examples directory should contain .x files"
    );

    let mut lowered = 0;
    let mut skipped = 0;
    let mut failures = Vec::new();
    for path in &files {
        let Ok(source) = std::fs::read_to_string(path) else {
            continue;
        };
        let session = Session::new();
        let file = FileId::new(0);
        session.set_source(file, source.as_str());
        let project_dir = path.parent().unwrap_or_else(|| Path::new("."));
        session.set_module_loader(Arc::new(DiskModuleLoader::new(stdlib_dir(), project_dir)));

        if session.prepare(file).is_err() || session.check(file).is_err() {
            skipped += 1;
            continue;
        }
        // Every stage must hold on real MIR: SSA verification, borrow
        // inference, dup insertion, dup+drop insertion (both re-verified), the
        // RC ownership analysis, and finally de-lowering the inserted module
        // back to MIR and LIR so the operations reach the backends.
        let outcome = session
            .ssa(file)
            .map_err(|error| format!("SSA: {error}"))
            .and_then(|_| {
                session
                    .borrows(file)
                    .map_err(|error| format!("borrows: {error}"))
            })
            .and_then(|_| {
                session
                    .insert_dups(file)
                    .map_err(|error| format!("dup insertion: {error}"))
            })
            .and_then(|_| {
                session
                    .insert_perceus_ops(file)
                    .map_err(|error| format!("Perceus insertion: {error}"))
            })
            .and_then(|insertion| {
                let mir = session.mir(file).map_err(|error| format!("MIR: {error}"))?;
                let demir = x_mir::lower_ssa_to_mir(&mir, &insertion.module)
                    .map_err(|error| format!("SSA de-lowering: {error}"))?;
                x_lir::lower_mir_to_lir(&demir).map_err(|error| format!("de-SSA LIR: {error}"))?;
                Ok(())
            })
            .and_then(|_| {
                session
                    .ownership(file)
                    .map_err(|error| format!("ownership: {error}"))
            });
        match outcome {
            Ok(_) => lowered += 1,
            Err(error) => failures.push(format!("{} ({error})", path.display())),
        }
    }

    assert!(
        failures.is_empty(),
        "{} example(s) failed SSA lowering:\n{}",
        failures.len(),
        failures.join("\n")
    );
    assert_eq!(
        lowered + skipped,
        files.len(),
        "every example should be lowered or skipped"
    );
    assert!(
        lowered >= 40,
        "expected at least 40 type-checking examples to lower to SSA, got {lowered}"
    );
}

//! Reference-counted runtime tests.
//!
//! Compiles `library/runtime/xrt.c` together with a small C harness and runs
//! it under `XRT_DEBUG_ALLOC=1`. This is the first end-to-end check of the
//! M4 runtime contract: an `xrt_alloc` object is reclaimed when its count
//! reaches zero, the drop callback runs exactly once, static objects are
//! ignored, leaks are reported, a double release is diagnosed, a
//! uniquely-owned block is recycled in place by `xrt_reuse` (or replaced when
//! it is too small), and `xrt_reuse_fields` recycles an aggregate while
//! releasing its old masked children and adopting the new field mask.
//!
//! The test is skipped when neither `zig` nor (on non-Windows hosts) `cc` is
//! available; it never weakens the assertion in that case.

use std::path::{Path, PathBuf};
use std::process::{Command, Output};

use tempfile::TempDir;

#[derive(Clone, Copy, Debug)]
enum CCompiler {
    Zig,
    Cc,
}

fn find_c_compiler() -> Option<CCompiler> {
    let zig = Command::new("zig")
        .arg("version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if zig {
        return Some(CCompiler::Zig);
    }
    if !cfg!(windows) {
        let cc = Command::new("cc")
            .arg("--version")
            .output()
            .map(|output| output.status.success())
            .unwrap_or(false);
        if cc {
            return Some(CCompiler::Cc);
        }
    }
    None
}

fn repo_root() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .and_then(Path::parent)
        .expect("compiler crate lives under the repository root")
        .to_path_buf()
}

fn build_harness(compiler: CCompiler, dir: &Path) -> PathBuf {
    let root = repo_root();
    let runtime = root.join("library").join("runtime");
    let harness = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("tests")
        .join("fixtures")
        .join("runtime_rc_harness.c");
    let executable = dir.join(format!(
        "runtime_rc_harness{}",
        std::env::consts::EXE_SUFFIX
    ));

    let mut command = match compiler {
        CCompiler::Zig => {
            let mut command = Command::new("zig");
            command.args(["cc", "-std=c11", "-O1"]);
            command
        }
        CCompiler::Cc => {
            let mut command = Command::new("cc");
            command.args(["-std=c11", "-O1"]);
            command
        }
    };
    if !cfg!(windows) {
        command.arg("-pthread");
    }
    command
        .arg("-I")
        .arg(&runtime)
        .arg(&harness)
        .arg(runtime.join("xrt.c"))
        .arg("-o")
        .arg(&executable);

    let output = command
        .output()
        .unwrap_or_else(|error| panic!("failed to run the C compiler: {error}"));
    assert!(
        output.status.success(),
        "compiling the runtime RC harness failed:\n{}",
        String::from_utf8_lossy(&output.stderr)
    );
    executable
}

fn run_harness(executable: &Path, mode: &str) -> Output {
    Command::new(executable)
        .arg(mode)
        .env("XRT_DEBUG_ALLOC", "1")
        .output()
        .unwrap_or_else(|error| panic!("failed to run the RC harness: {error}"))
}

fn stderr(output: &Output) -> String {
    String::from_utf8_lossy(&output.stderr).into_owned()
}

fn stdout(output: &Output) -> String {
    String::from_utf8_lossy(&output.stdout).into_owned()
}

#[test]
fn runtime_refcount_reclaims_and_reports_leaks() {
    let Some(compiler) = find_c_compiler() else {
        eprintln!("skipping runtime RC harness: no C compiler available");
        return;
    };
    let dir = TempDir::new().expect("temporary directory");
    let executable = build_harness(compiler, dir.path());

    let okay = run_harness(&executable, "ok");
    assert!(
        okay.status.success(),
        "RC harness `ok` failed with {:?}:\nstdout:\n{}\nstderr:\n{}",
        okay.status.code(),
        stdout(&okay),
        stderr(&okay)
    );
    assert!(stdout(&okay).contains("mode=ok drops=1 live=0"));
    assert!(
        stderr(&okay).contains("debug allocator: 0 live allocation(s)"),
        "expected a zero-leak report, got:\n{}",
        stderr(&okay)
    );

    let leaked = run_harness(&executable, "leak");
    assert!(
        leaked.status.success(),
        "RC harness `leak` failed with {:?}:\n{}",
        leaked.status.code(),
        stderr(&leaked)
    );
    assert!(stdout(&leaked).contains("mode=leak"));
    assert!(
        stderr(&leaked).contains("debug allocator: 1 live allocation(s)"),
        "expected one leaked allocation, got:\n{}",
        stderr(&leaked)
    );

    let double = run_harness(&executable, "double");
    assert!(
        !double.status.success(),
        "a double release must terminate the process"
    );
    assert!(
        stderr(&double).contains("release of untracked or already freed object"),
        "expected a double-release diagnostic, got:\n{}",
        stderr(&double)
    );
    assert!(!stdout(&double).contains("double-release-not-detected"));

    let reuse = run_harness(&executable, "reuse");
    assert!(
        reuse.status.success(),
        "RC harness `reuse` failed with {:?}:\nstdout:\n{}\nstderr:\n{}",
        reuse.status.code(),
        stdout(&reuse),
        stderr(&reuse)
    );
    assert!(stdout(&reuse).contains("mode=reuse same=1 old_drops=1 new_drops=1 live=0"));
    assert!(stderr(&reuse).contains("debug allocator: 0 live allocation(s)"));

    let grow = run_harness(&executable, "grow");
    assert!(
        grow.status.success(),
        "RC harness `grow` failed with {:?}:\nstdout:\n{}\nstderr:\n{}",
        grow.status.code(),
        stdout(&grow),
        stderr(&grow)
    );
    assert!(stdout(&grow).contains("mode=grow old_drops=1 new_drops=1 live=0"));
    assert!(stderr(&grow).contains("debug allocator: 0 live allocation(s)"));

    let boxed = run_harness(&executable, "boxed");
    assert!(boxed.status.success(), "{}", stderr(&boxed));
    assert!(stdout(&boxed).contains("mode=boxed live=0"));

    let growth = run_harness(&executable, "registry_growth");
    assert!(growth.status.success(), "{}", stderr(&growth));
    assert!(stdout(&growth).contains("mode=registry_growth live=0"));

    let shared = run_harness(&executable, "reuse_shared");
    assert!(shared.status.success(), "{}", stderr(&shared));
    assert!(stdout(&shared).contains("mode=reuse_shared same=0 live=0"));

    let fields = run_harness(&executable, "fields");
    assert!(
        fields.status.success(),
        "RC harness `fields` failed with {:?}:\nstdout:\n{}\nstderr:\n{}",
        fields.status.code(),
        stdout(&fields),
        stderr(&fields)
    );
    assert!(stdout(&fields).contains("mode=fields live=0"));
    assert!(stderr(&fields).contains("debug allocator: 0 live allocation(s)"));

    let reuse_fields = run_harness(&executable, "reuse_fields");
    assert!(
        reuse_fields.status.success(),
        "RC harness `reuse_fields` failed with {:?}:\nstdout:\n{}\nstderr:\n{}",
        reuse_fields.status.code(),
        stdout(&reuse_fields),
        stderr(&reuse_fields)
    );
    assert!(stdout(&reuse_fields).contains("mode=reuse_fields same=1 live=0"));
    assert!(stderr(&reuse_fields).contains("debug allocator: 0 live allocation(s)"));
}

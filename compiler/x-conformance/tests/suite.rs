//! CI gate: every conformance case must pass against the interpreter oracle.
//!
//! The interpreter is the semantic reference (ADR-017), so this test locks
//! language behavior independently of any backend. Backend runners consume
//! the same cases through the `x-conformance` binary.

use std::path::PathBuf;

use x_conformance::{
    discover, run_case, CXirOracle, CaseStatus, CsharpXirOracle, ErlangXirOracle,
    InterpreterOracle, JavaXirOracle, LlvmXirOracle, NativeXirOracle, Oracle, PythonXirOracle,
    RustXirOracle, SwiftXirOracle, TsXirOracle, XirOracle, ZigXirOracle,
};

#[test]
fn full_suite_passes_against_interpreter_oracle() {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");
    assert!(
        cases.len() >= 100,
        "M5 baseline is 100 cases, found {}",
        cases.len()
    );

    let oracle = InterpreterOracle;
    let mut failures = Vec::new();
    for loaded in &cases {
        let result = run_case(loaded, &oracle);
        if result.status != CaseStatus::Passed {
            failures.push(format!(
                "{} ({:?}): {:?}",
                result.id, result.status, result.mismatches
            ));
        }
        if let Some(outcome) = &result.outcome {
            if result.status == CaseStatus::Failed && !outcome.stderr.is_empty() {
                failures.push(format!("{} stderr: {}", result.id, outcome.stderr));
            }
        }
    }

    assert!(
        failures.is_empty(),
        "{} conformance case(s) failed:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check: wherever the XIR reference executor can run a case, its
/// observable behavior must match the same expectations. Unsupported subset
/// cases are skipped (counted), but the supported fraction must stay large
/// so the executor cannot silently shrink to nothing.
#[test]
fn supported_cases_pass_against_xir_oracle() {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = XirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        // try/catch lowers to effect operations the reference executor does
        // not model yet; the case stays covered by the interpreter oracle.
        if loaded.case.id == "core/control/try_catch" {
            continue;
        }
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Error-message cases assert interpreter wording; the XIR
                    // executor legitimately phrases runtime errors its own
                    // way, so only stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "XIR executor supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} XIR-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check: wherever the TypeScript XIR emitter can run a case (emitted
/// JS executed under Node), its observable behavior must match. Node absence
/// skips the whole gate; emitter-subset gaps skip per case, but the supported
/// fraction must stay large so the emitter cannot silently shrink.
#[test]
fn supported_cases_pass_against_ts_oracle() {
    let node_ok = std::process::Command::new("node")
        .arg("--version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if !node_ok {
        eprintln!("node unavailable; TS oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = TsXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine (Node vs XIR
                    // executor); only stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "TS emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} TS-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check: wherever the Zig XIR emitter can run a case (emitted Zig
/// executed with `zig run`), its observable behavior must match. Zig absence
/// skips the whole gate; emitter-subset gaps skip per case, but the supported
/// fraction must stay large so the emitter cannot silently shrink.
#[test]
fn supported_cases_pass_against_zig_oracle() {
    let zig_ok = std::process::Command::new("zig")
        .arg("version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if !zig_ok {
        eprintln!("zig unavailable; Zig oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = ZigXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "Zig emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} Zig-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check for the native XIR emitter oracle (`x-codegen-native`):
/// lower to XIR, emit machine code, link with `zig cc`, run. Zig absence
/// skips the gate; supported count must stay >= 40.
#[test]
fn supported_cases_pass_against_native_oracle() {
    let zig_ok = std::process::Command::new("zig")
        .arg("version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if !zig_ok {
        eprintln!("zig unavailable; Native oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = NativeXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "Native emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} Native-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check for the LLVM XIR emitter oracle (`x-codegen-llvm`): lower to
/// XIR, emit LLVM IR, compile/link with `zig cc`, run. Zig absence skips the
/// gate; supported count must stay >= 40.
#[test]
fn supported_cases_pass_against_llvm_oracle() {
    let zig_ok = std::process::Command::new("zig")
        .arg("version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if !zig_ok {
        eprintln!("zig unavailable; LLVM oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = LlvmXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "LLVM emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} LLVM-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check for the Python XIR emitter oracle (`x-codegen-python`):
/// lower to XIR, emit Python source, run under Python 3. Python absence
/// skips the gate; supported count must stay >= 40.
#[test]
fn supported_cases_pass_against_python_oracle() {
    let python_ok = ["python", "python3"].iter().any(|candidate| {
        std::process::Command::new(candidate)
            .arg("--version")
            .output()
            .map(|output| output.status.success())
            .unwrap_or(false)
    });
    if !python_ok {
        eprintln!("python unavailable; Python oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = PythonXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "Python emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} Python-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check for the Rust XIR emitter oracle (`x-codegen-rust`):
/// lower to XIR, emit Rust source, compile with `rustc`, and run. `rustc`
/// absence skips the gate; supported count must stay >= 40.
#[test]
fn supported_cases_pass_against_rust_oracle() {
    let rustc_ok = std::process::Command::new("rustc")
        .arg("--version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if !rustc_ok {
        eprintln!("rustc unavailable; Rust oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = RustXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "Rust emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} Rust-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check for the C XIR emitter oracle (`x-codegen-c`): lower to XIR,
/// emit C source, compile with `zig cc`, and run. `zig` absence skips the
/// gate; supported count must stay >= 40.
#[test]
fn supported_cases_pass_against_c_oracle() {
    let zig_ok = std::process::Command::new("zig")
        .arg("version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if !zig_ok {
        eprintln!("zig unavailable; C oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = CXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "C emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} C-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check for the Java XIR emitter oracle (`x-codegen-java`): lower
/// to XIR, emit Java source, compile with `javac`, and run. `javac`
/// absence skips the gate; supported count must stay >= 40.
#[test]
fn supported_cases_pass_against_java_oracle() {
    let javac_ok = std::process::Command::new("javac")
        .arg("-version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if !javac_ok {
        eprintln!("javac unavailable; Java oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = JavaXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "Java emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} Java-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check for the C# XIR emitter oracle (`x-codegen-csharp`): lower
/// to XIR, emit C# source, build with `dotnet build`, and run the dll.
/// `dotnet` absence skips the gate; supported count must stay >= 40.
#[test]
fn supported_cases_pass_against_csharp_oracle() {
    let dotnet_ok = std::process::Command::new("dotnet")
        .arg("--version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if !dotnet_ok {
        eprintln!("dotnet unavailable; C# oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = CsharpXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "C# emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} CSharp-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check for the Swift XIR emitter oracle (`x-codegen-swift`): lower
/// to XIR, emit Swift source, compile with `swiftc`, and run. `swiftc`
/// absence skips the gate; supported count must stay >= 40.
#[test]
fn supported_cases_pass_against_swift_oracle() {
    let swiftc_ok = std::process::Command::new("swiftc")
        .arg("--version")
        .output()
        .map(|output| output.status.success())
        .unwrap_or(false);
    if !swiftc_ok {
        eprintln!("swiftc unavailable; Swift oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = SwiftXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "Swift emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} Swift-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

/// Cross-check for the Erlang XIR emitter oracle (`x-codegen-erlang`):
/// lower to XIR, emit Erlang source, compile with `erlc`, and run.
/// `erlc` absence skips the gate; supported count must stay >= 40.
///
/// Ignored for now: the Erlang backend is deferred. With OTP installed the
/// real run scores 62/104 and at least one case loops forever in the
/// generated dispatch code, and the oracle subprocess has no timeout. Run
/// manually while working on the backend:
/// `cargo test -p x-conformance -- --ignored supported_cases_pass_against_erlang_oracle`.
#[ignore = "deferred: Erlang backend not conformant yet (62/104, can hang)"]
#[test]
fn supported_cases_pass_against_erlang_oracle() {
    let erlc_ok = std::process::Command::new("erlc")
        .arg("-version")
        .output()
        .is_ok();
    if !erlc_ok {
        eprintln!("erlc unavailable; Erlang oracle cross-check skipped");
        return;
    }

    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let cases = discover(&root).expect("conformance cases must load");

    let oracle = ErlangXirOracle;
    let mut supported = 0usize;
    let mut failures = Vec::new();
    for loaded in &cases {
        match oracle.run(&loaded.case.source) {
            Ok(outcome) => {
                supported += 1;
                let mismatches = x_conformance::compare(&loaded.case, &outcome);
                if !mismatches.is_empty() {
                    // Runtime-error wording is per-engine; only
                    // stdout/exit_code mismatches fail here.
                    let hard: Vec<_> = mismatches.iter().filter(|m| m.field != "stderr").collect();
                    if !hard.is_empty() {
                        failures.push(format!(
                            "{}: {:?} (stderr: {})",
                            loaded.case.id, mismatches, outcome.stderr
                        ));
                    }
                }
            }
            Err(_) => {}
        }
    }

    assert!(
        supported >= 40,
        "Erlang emitter supported only {supported} cases; subset must not shrink silently"
    );
    assert!(
        failures.is_empty(),
        "{} Erlang-oracle case(s) mismatched:\n{}",
        failures.len(),
        failures.join("\n")
    );
}

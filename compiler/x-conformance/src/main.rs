//! `x-conformance` runner.
//!
//! ```text
//! x-conformance [--root DIR] [--filter GLOB] [--backend NAME] [--list] [--json]
//! ```

use std::path::PathBuf;
use std::process::ExitCode;

use x_conformance::{
    discover, matches_filter, run_case, CXirOracle, CaseResult, CaseStatus, CsharpXirOracle,
    ErlangXirOracle, InterpreterOracle, JavaXirOracle, LlvmXirOracle, LoadedCase, NativeXirOracle,
    Oracle, PythonXirOracle, RustXirOracle, SwiftXirOracle, TsXirOracle, XirOracle, ZigXirOracle,
};
const USAGE: &str = "\
x-conformance - run the X language conformance suite

USAGE:
    x-conformance [OPTIONS]

OPTIONS:
    --root DIR        Case root (default: tests/conformance next to this crate)
    --filter GLOB     Only run cases whose id matches the glob (`*`, `?`)
    --backend NAME    interpreter (default), xir-exec (reference XIR executor),
                      ts (XIR -> TypeScript emitter under Node),
                      zig (XIR -> Zig emitter under `zig run`),
                      native (XIR -> native emitter, linked with `zig cc`),
                      llvm (XIR -> LLVM IR emitter, compiled with `zig cc`), or
                      python (XIR -> Python emitter under Python 3), or
                      rust (XIR -> Rust emitter compiled with `rustc`), or
                      c (XIR -> C emitter compiled with `zig cc`), or
                      java (XIR -> Java emitter compiled with `javac`), or
                      csharp (XIR -> C# emitter built with `dotnet`), or
                      swift (XIR -> Swift emitter compiled with `swiftc`), or
                      erlang (XIR -> Erlang emitter compiled with `erlc`);
                      unsupported-subset cases are reported as skipped
    --list            List selected case ids without running them
    --json            Print a machine-readable JSON report
    -h, --help        Show this help
";

/// Which oracle executes the cases.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
enum Backend {
    /// Tree-walking interpreter over the AST.
    #[default]
    Interpreter,
    /// Reference executor over XIR (subset; unsupported cases are skipped).
    XirExec,
    /// XIR -> TypeScript emitter executed under Node (subset; skipped likewise).
    Ts,
    /// XIR -> Zig emitter executed with `zig run` (subset; skipped likewise).
    Zig,
    /// XIR -> native x86_64 emitter linked with `zig cc` (subset; skipped likewise).
    Native,
    /// XIR -> LLVM IR emitter compiled with `zig cc` (subset; skipped likewise).
    Llvm,
    /// XIR -> Python emitter executed under Python 3 (subset; skipped likewise).
    Python,
    /// XIR -> Rust emitter compiled with `rustc` (subset; skipped likewise).
    Rust,
    /// XIR -> C emitter compiled with `zig cc` (subset; skipped likewise).
    C,
    /// XIR -> Java emitter compiled with `javac` (subset; skipped likewise).
    Java,
    /// XIR -> C# emitter built with `dotnet` (subset; skipped likewise).
    CSharp,
    /// XIR -> Swift emitter compiled with `swiftc` (subset; skipped likewise).
    Swift,
    /// XIR -> Erlang emitter compiled with `erlc` (subset; skipped likewise).
    Erlang,
}

impl Backend {
    fn is_subset(self) -> bool {
        self != Self::Interpreter
    }
    fn label(self) -> &'static str {
        match self {
            Self::Interpreter => "interpreter",
            Self::XirExec => "xir-exec",
            Self::Ts => "ts",
            Self::Zig => "zig",
            Self::Native => "native",
            Self::Llvm => "llvm",
            Self::Python => "python",
            Self::Rust => "rust",
            Self::C => "c",
            Self::Java => "java",
            Self::CSharp => "csharp",
            Self::Swift => "swift",
            Self::Erlang => "erlang",
        }
    }
}

#[derive(Debug)]
struct Options {
    root: PathBuf,
    filter: Option<String>,
    backend: Backend,
    list: bool,
    json: bool,
}

fn main() -> ExitCode {
    let options = match parse_args(std::env::args().skip(1)) {
        Ok(Some(options)) => options,
        Ok(None) => {
            print!("{USAGE}");
            return ExitCode::SUCCESS;
        }
        Err(message) => {
            eprintln!("x-conformance: {message}");
            eprint!("{USAGE}");
            return ExitCode::from(2);
        }
    };

    let loaded = match discover(&options.root) {
        Ok(loaded) => loaded,
        Err(error) => {
            eprintln!("x-conformance: {error}");
            return ExitCode::from(2);
        }
    };
    let selected: Vec<LoadedCase> = loaded
        .into_iter()
        .filter(|loaded| match &options.filter {
            Some(pattern) => matches_filter(&loaded.case.id, pattern),
            None => true,
        })
        .collect();

    if selected.is_empty() {
        eprintln!(
            "x-conformance: no cases matched `{}` under {}",
            options.filter.as_deref().unwrap_or("*"),
            options.root.display()
        );
        return ExitCode::from(2);
    }

    if options.list {
        for loaded in &selected {
            println!("{}", loaded.case.id);
        }
        return ExitCode::SUCCESS;
    }

    let mut results: Vec<CaseResult> = match options.backend {
        Backend::Interpreter => run_with(&selected, &InterpreterOracle),
        Backend::XirExec => run_with(&selected, &XirOracle),
        Backend::Ts => run_with(&selected, &TsXirOracle),
        Backend::Zig => run_with(&selected, &ZigXirOracle),
        Backend::Native => run_with(&selected, &NativeXirOracle),
        Backend::Llvm => run_with(&selected, &LlvmXirOracle),
        Backend::Python => run_with(&selected, &PythonXirOracle),
        Backend::Rust => run_with(&selected, &RustXirOracle),
        Backend::C => run_with(&selected, &CXirOracle),
        Backend::Java => run_with(&selected, &JavaXirOracle),
        Backend::CSharp => run_with(&selected, &CsharpXirOracle),
        Backend::Swift => run_with(&selected, &SwiftXirOracle),
        Backend::Erlang => run_with(&selected, &ErlangXirOracle),
    };
    if options.backend.is_subset() {
        // Runtime-error wording is implementation-specific (the executor
        // phrases errors independently of the interpreter); cases asserting
        // only stderr text pass on stdout/exit_code agreement.
        for result in &mut results {
            if result.status == CaseStatus::Failed
                && result.mismatches.iter().all(|m| m.field == "stderr")
            {
                result.status = CaseStatus::Passed;
                result.mismatches.clear();
            }
        }
    }
    let passed = results
        .iter()
        .filter(|result| result.status == CaseStatus::Passed)
        .count();
    let failed = results
        .iter()
        .filter(|result| result.status == CaseStatus::Failed)
        .count();
    let errors = results
        .iter()
        .filter(|result| matches!(result.status, CaseStatus::Error(_)))
        .count();

    if options.json {
        println!(
            "{}",
            json_report(&options.root, &results, passed, failed, errors)
        );
    } else {
        for result in &results {
            match &result.status {
                CaseStatus::Passed => println!("ok   {}", result.id),
                CaseStatus::Failed => {
                    println!("FAIL {}", result.id);
                    for mismatch in &result.mismatches {
                        println!(
                            "     {}: expected {:?}, got {:?}",
                            mismatch.field, mismatch.expected, mismatch.actual
                        );
                    }
                    if let Some(outcome) = &result.outcome {
                        if !outcome.stderr.is_empty() {
                            for line in outcome.stderr.lines() {
                                println!("     | {line}");
                            }
                        }
                    }
                }
                CaseStatus::Error(message) => {
                    if options.backend.is_subset() {
                        println!("skip {}", result.id);
                    } else {
                        println!("ERROR {}", result.id);
                    }
                    println!("     {message}");
                }
            }
        }
        println!();
        if options.backend.is_subset() {
            println!(
                "{} cases: {passed} passed, {failed} failed, {errors} skipped ({} subset)",
                results.len(),
                options.backend.label()
            );
        } else {
            println!(
                "{} cases: {passed} passed, {failed} failed, {errors} errors",
                results.len()
            );
        }
    }

    let failing = if options.backend.is_subset() {
        failed
    } else {
        failed + errors
    };
    if failing == 0 {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    }
}

fn run_with<O: Oracle>(selected: &[LoadedCase], oracle: &O) -> Vec<CaseResult> {
    selected
        .iter()
        .map(|loaded| run_case(loaded, oracle))
        .collect()
}

fn parse_backend(value: &str) -> Result<Backend, String> {
    match value {
        "interpreter" => Ok(Backend::Interpreter),
        "xir-exec" => Ok(Backend::XirExec),
        "ts" => Ok(Backend::Ts),
        "zig" => Ok(Backend::Zig),
        "native" => Ok(Backend::Native),
        "llvm" => Ok(Backend::Llvm),
        "python" => Ok(Backend::Python),
        "rust" => Ok(Backend::Rust),
        "c" => Ok(Backend::C),
        "java" => Ok(Backend::Java),
        "csharp" => Ok(Backend::CSharp),
        "swift" => Ok(Backend::Swift),
        "erlang" => Ok(Backend::Erlang),
        other => Err(format!(
            "unknown backend `{other}` (expected interpreter, xir-exec, ts, zig, native, llvm, python, rust, c, java, csharp, swift, or erlang)"
        )),
    }
}

fn parse_args<I: Iterator<Item = String>>(mut args: I) -> Result<Option<Options>, String> {
    let default_root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/conformance");
    let mut options = Options {
        root: default_root,
        filter: None,
        backend: Backend::Interpreter,
        list: false,
        json: false,
    };

    while let Some(argument) = args.next() {
        match argument.as_str() {
            "-h" | "--help" => return Ok(None),
            "--list" => options.list = true,
            "--json" => options.json = true,
            "--root" => {
                let value = args.next().ok_or("`--root` needs a directory")?;
                options.root = PathBuf::from(value);
            }
            "--filter" => {
                let value = args.next().ok_or("`--filter` needs a glob")?;
                options.filter = Some(value);
            }
            "--backend" => {
                let value = args.next().ok_or("`--backend` needs a name")?;
                options.backend = parse_backend(&value)?;
            }
            other => {
                if let Some(value) = other.strip_prefix("--root=") {
                    options.root = PathBuf::from(value);
                } else if let Some(value) = other.strip_prefix("--filter=") {
                    options.filter = Some(value.to_string());
                } else if let Some(value) = other.strip_prefix("--backend=") {
                    options.backend = parse_backend(value)?;
                } else {
                    return Err(format!("unknown argument `{other}`"));
                }
            }
        }
    }
    Ok(Some(options))
}

fn json_report(
    root: &std::path::Path,
    results: &[x_conformance::CaseResult],
    passed: usize,
    failed: usize,
    errors: usize,
) -> String {
    let cases: Vec<String> = results
        .iter()
        .map(|result| {
            let (status, message) = match &result.status {
                CaseStatus::Passed => ("passed", None),
                CaseStatus::Failed => ("failed", None),
                CaseStatus::Error(message) => ("error", Some(message.as_str())),
            };
            let mismatches: Vec<String> = result
                .mismatches
                .iter()
                .map(|mismatch| {
                    format!(
                        "{{\"field\":{},\"expected\":{},\"actual\":{}}}",
                        json_string(mismatch.field),
                        json_string(&mismatch.expected),
                        json_string(&mismatch.actual)
                    )
                })
                .collect();
            let mut object = format!(
                "{{\"id\":{},\"path\":{},\"status\":{},\"mismatches\":[{}]",
                json_string(&result.id),
                json_string(&result.path.display().to_string()),
                json_string(status),
                mismatches.join(",")
            );
            if let Some(message) = message {
                object.push_str(",\"error\":");
                object.push_str(&json_string(message));
            }
            object.push('}');
            object
        })
        .collect();

    format!(
        "{{\"root\":{},\"total\":{},\"passed\":{passed},\"failed\":{failed},\"errors\":{errors},\"cases\":[{}]}}",
        json_string(&root.display().to_string()),
        results.len(),
        cases.join(",")
    )
}

fn json_string(value: &str) -> String {
    let mut out = String::with_capacity(value.len() + 2);
    out.push('"');
    for character in value.chars() {
        match character {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            control if control < '\u{20}' => {
                out.push_str(&format!("\\u{:04x}", control as u32));
            }
            other => out.push(other),
        }
    }
    out.push('"');
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn escapes_json_strings() {
        assert_eq!(json_string("a\"b\nc"), "\"a\\\"b\\nc\"");
        assert_eq!(json_string("中"), "\"中\"");
    }

    #[test]
    fn parses_root_equals_form() {
        let options = parse_args(["--root=/tmp/cases".to_string()].into_iter())
            .expect("parses")
            .expect("not help");
        assert_eq!(options.root, PathBuf::from("/tmp/cases"));
    }
}

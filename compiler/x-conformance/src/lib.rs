//! X conformance suite: TOML cases, discovery, and the interpreter oracle.
//!
//! The interpreter is the semantic oracle for backend-independent language
//! behavior. [`XirOracle`] is a second, XIR-level oracle (the reference
//! executor in `x-xir`) cross-checking the same expectations on the subset
//! it supports. Native backend matrices are parsed from `[targets]` today;
//! wiring each backend runner is part of the backend-migration milestone.

pub mod toml;

use std::fmt;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use x_base::FileId;
use x_driver::{DiskModuleLoader, Session};
use x_interpreter::Interpreter;
use x_xir::{ExecError, ExecValue, XirExecutor};

use toml::Value;

/// One conformance case.
#[derive(Clone, Debug, PartialEq)]
pub struct Case {
    /// Stable case id, e.g. `core/arith/add`.
    pub id: String,
    /// X source text.
    pub source: String,
    /// Expected process exit code (default 0).
    pub exit_code: i32,
    /// Exact stdout, when asserted.
    pub stdout: Option<String>,
    /// Substrings that must appear in stderr.
    pub stderr_contains: Vec<String>,
    /// Backends that must pass (tier 1).
    pub tier1: Vec<String>,
    /// Backends that must pass or be declared as a known difference (tier 2).
    pub tier2: Vec<String>,
    /// Optional SPEC section reference.
    pub spec: Option<String>,
    /// Optional case tier (`core`, `stdlib`, `effect`, ...).
    pub tier: Option<String>,
}

/// A case together with the file it came from.
#[derive(Clone, Debug, PartialEq)]
pub struct LoadedCase {
    /// Source path.
    pub path: PathBuf,
    /// Parsed case.
    pub case: Case,
}

/// Why a case could not be loaded.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum CaseError {
    /// Filesystem failure.
    Io {
        /// Path involved.
        path: PathBuf,
        /// OS error text.
        message: String,
    },
    /// TOML syntax failure.
    Toml {
        /// Path involved.
        path: PathBuf,
        /// Parser error.
        error: toml::TomlError,
    },
    /// A required field is missing.
    Missing {
        /// Path involved.
        path: PathBuf,
        /// Field name.
        field: &'static str,
    },
    /// A field has the wrong type.
    Type {
        /// Path involved.
        path: PathBuf,
        /// Field name.
        field: &'static str,
        /// Expected type description.
        expected: &'static str,
    },
    /// An unknown section or key, usually a typo.
    Unknown {
        /// Path involved.
        path: PathBuf,
        /// Section or `section.key`.
        name: String,
    },
}

impl fmt::Display for CaseError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Io { path, message } => write!(f, "{}: {message}", path.display()),
            Self::Toml { path, error } => write!(f, "{}: {error}", path.display()),
            Self::Missing { path, field } => {
                write!(f, "{}: missing `{field}`", path.display())
            }
            Self::Type {
                path,
                field,
                expected,
            } => write!(f, "{}: `{field}` must be {expected}", path.display()),
            Self::Unknown { path, name } => {
                write!(f, "{}: unknown field `{name}`", path.display())
            }
        }
    }
}

impl std::error::Error for CaseError {}

impl Case {
    /// Parses one TOML case.
    ///
    /// # Errors
    ///
    /// Returns [`CaseError`] for syntax errors, missing fields, wrong types, and
    /// unknown keys.
    pub fn parse(path: &Path, text: &str) -> Result<Self, CaseError> {
        let document = toml::parse(text).map_err(|error| CaseError::Toml {
            path: path.to_path_buf(),
            error,
        })?;

        for section in ["case", "targets"] {
            if let Some(table) = document.section(section) {
                for key in table.keys() {
                    let allowed = match section {
                        "case" => matches!(
                            key.as_str(),
                            "id" | "source"
                                | "stdout"
                                | "exit_code"
                                | "stderr_contains"
                                | "spec"
                                | "tier"
                        ),
                        _ => matches!(key.as_str(), "tier1" | "tier2"),
                    };
                    if !allowed {
                        return Err(CaseError::Unknown {
                            path: path.to_path_buf(),
                            name: format!("{section}.{key}"),
                        });
                    }
                }
            }
        }

        let source = required_string(&document, path, "case", "source")?;
        // Discovery fills the path-derived id when the case omits it; parsing a
        // single file can leave it empty.
        let id = optional_string(&document, path, "case", "id")?.unwrap_or_default();
        let exit_code = optional_integer(&document, path, "case", "exit_code")?.unwrap_or(0);
        let stdout = optional_string(&document, path, "case", "stdout")?;
        let stderr_contains = optional_string_array(&document, path, "case", "stderr_contains")?;
        let spec = optional_string(&document, path, "case", "spec")?;
        let tier = optional_string(&document, path, "case", "tier")?;
        let tier1 = optional_string_array(&document, path, "targets", "tier1")?;
        let tier2 = optional_string_array(&document, path, "targets", "tier2")?;

        let exit_code = i32::try_from(exit_code).map_err(|_| CaseError::Type {
            path: path.to_path_buf(),
            field: "exit_code",
            expected: "a 32-bit signed integer",
        })?;

        Ok(Self {
            id,
            source,
            exit_code,
            stdout,
            stderr_contains,
            tier1,
            tier2,
            spec,
            tier,
        })
    }
}

fn optional_string(
    document: &toml::Document,
    path: &Path,
    section: &str,
    key: &str,
) -> Result<Option<String>, CaseError> {
    match document.get(section, key) {
        None => Ok(None),
        Some(Value::String(value)) => Ok(Some(value.clone())),
        Some(_) => Err(CaseError::Type {
            path: path.to_path_buf(),
            field: leak_field(section, key),
            expected: "a string",
        }),
    }
}

fn required_string(
    document: &toml::Document,
    path: &Path,
    section: &str,
    key: &str,
) -> Result<String, CaseError> {
    optional_string(document, path, section, key)?.ok_or_else(|| CaseError::Missing {
        path: path.to_path_buf(),
        field: leak_field(section, key),
    })
}

fn optional_integer(
    document: &toml::Document,
    path: &Path,
    section: &str,
    key: &str,
) -> Result<Option<i64>, CaseError> {
    match document.get(section, key) {
        None => Ok(None),
        Some(Value::Integer(value)) => Ok(Some(*value)),
        Some(_) => Err(CaseError::Type {
            path: path.to_path_buf(),
            field: leak_field(section, key),
            expected: "an integer",
        }),
    }
}

fn optional_string_array(
    document: &toml::Document,
    path: &Path,
    section: &str,
    key: &str,
) -> Result<Vec<String>, CaseError> {
    match document.get(section, key) {
        None => Ok(Vec::new()),
        Some(Value::Array(values)) => values
            .iter()
            .map(|value| match value {
                Value::String(text) => Ok(text.clone()),
                _ => Err(CaseError::Type {
                    path: path.to_path_buf(),
                    field: leak_field(section, key),
                    expected: "an array of strings",
                }),
            })
            .collect(),
        Some(_) => Err(CaseError::Type {
            path: path.to_path_buf(),
            field: leak_field(section, key),
            expected: "an array of strings",
        }),
    }
}

/// Field names the schema declares; fixed strings do not need allocation.
fn leak_field(section: &str, key: &str) -> &'static str {
    match (section, key) {
        ("case", "source") => "case.source",
        ("case", "id") => "case.id",
        ("case", "stdout") => "case.stdout",
        ("case", "exit_code") => "case.exit_code",
        ("case", "stderr_contains") => "case.stderr_contains",
        ("case", "spec") => "case.spec",
        ("case", "tier") => "case.tier",
        ("targets", "tier1") => "targets.tier1",
        ("targets", "tier2") => "targets.tier2",
        _ => "case.<unknown>",
    }
}

/// Recursively discovers `*.toml` cases, sorted by path.
///
/// # Errors
///
/// Returns [`CaseError`] if a directory cannot be read or a case is invalid.
pub fn discover(root: &Path) -> Result<Vec<LoadedCase>, CaseError> {
    let mut paths = Vec::new();
    collect_paths(root, &mut paths)?;
    paths.sort();

    let mut cases = Vec::with_capacity(paths.len());
    for path in paths {
        let text = std::fs::read_to_string(&path).map_err(|error| CaseError::Io {
            path: path.clone(),
            message: error.to_string(),
        })?;
        let mut case = Case::parse(&path, &text)?;
        if case.id.is_empty() {
            case.id = case_id(root, &path);
        }
        resolve_source_file(&path, &mut case)?;
        cases.push(LoadedCase { case, path });
    }
    Ok(cases)
}

/// Derives `core/arith/add` from `<root>/core/arith/add.toml`.
fn case_id(root: &Path, path: &Path) -> String {
    let relative = path.strip_prefix(root).unwrap_or(path);
    let id = relative.to_string_lossy().replace('\\', "/");
    id.strip_suffix(".toml").unwrap_or(&id).to_string()
}

/// Expands `source = "file.x"` relative to the case file.
fn resolve_source_file(path: &Path, case: &mut Case) -> Result<(), CaseError> {
    if case.source.contains('\n') || !case.source.ends_with(".x") {
        return Ok(());
    }
    let base = path.parent().unwrap_or_else(|| Path::new("."));
    let source_path = base.join(&case.source);
    let Ok(text) = std::fs::read_to_string(&source_path) else {
        // Not a file reference after all; keep the inline text.
        return Ok(());
    };
    case.source = text;
    Ok(())
}

fn collect_paths(root: &Path, paths: &mut Vec<PathBuf>) -> Result<(), CaseError> {
    let entries = std::fs::read_dir(root).map_err(|error| CaseError::Io {
        path: root.to_path_buf(),
        message: error.to_string(),
    })?;
    for entry in entries {
        let entry = entry.map_err(|error| CaseError::Io {
            path: root.to_path_buf(),
            message: error.to_string(),
        })?;
        let path = entry.path();
        if path.is_dir() {
            if path.file_name().and_then(|name| name.to_str()) != Some("known-diff") {
                collect_paths(&path, paths)?;
            }
        } else if path.extension().and_then(|ext| ext.to_str()) == Some("toml") {
            paths.push(path);
        }
    }
    Ok(())
}

/// Simple `*`/`?` glob used by `--filter`.
#[must_use]
pub fn matches_filter(id: &str, pattern: &str) -> bool {
    fn glob(pattern: &[u8], text: &[u8]) -> bool {
        match pattern.split_first() {
            None => text.is_empty(),
            Some((b'*', rest)) => {
                glob(rest, text) || (!text.is_empty() && glob(pattern, &text[1..]))
            }
            Some((b'?', rest)) => !text.is_empty() && glob(rest, &text[1..]),
            Some((byte, rest)) => !text.is_empty() && text[0] == *byte && glob(rest, &text[1..]),
        }
    }
    glob(pattern.as_bytes(), id.as_bytes())
}

/// What one program run produced.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Outcome {
    /// Exit code (`main`'s integer return, or 1 on a compiler/runtime error).
    pub exit_code: i32,
    /// Captured stdout.
    pub stdout: String,
    /// Compiler or interpreter diagnostics.
    pub stderr: String,
}

/// Runs a source file and returns its observable behavior.
pub trait Oracle {
    /// Runs `source`.
    ///
    /// # Errors
    ///
    /// Returns a message when the oracle itself fails to run the case; a
    /// program whose compilation or execution fails should instead return an
    /// [`Outcome`] with a non-zero exit code and diagnostics.
    fn run(&self, source: &str) -> Result<Outcome, String>;
}

/// Locates the repository's `library/stdlib`.
///
/// Conformance cases are developed and run from the repository; an installed
/// layout can point at its root with `X_ROOT`.
#[must_use]
pub fn find_stdlib_dir() -> Option<PathBuf> {
    let mut candidates = Vec::new();
    if let Ok(root) = std::env::var("X_ROOT") {
        candidates.push(PathBuf::from(root).join("library/stdlib"));
    }
    if let Ok(manifest) = std::env::var("CARGO_MANIFEST_DIR") {
        candidates.push(PathBuf::from(manifest).join("../../library/stdlib"));
    }
    candidates.push(PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../library/stdlib"));
    candidates.push(PathBuf::from("library/stdlib"));
    candidates.push(PathBuf::from("../library/stdlib"));
    candidates
        .into_iter()
        .find(|candidate| candidate.is_dir())
        .map(|candidate| candidate.canonicalize().unwrap_or(candidate))
}

/// Interpreter oracle: parse, type check, then interpret with output captured.
#[derive(Clone, Copy, Debug, Default)]
pub struct InterpreterOracle;

impl Oracle for InterpreterOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_interpreter_on_big_stack)
    }
}

/// Runs `work` on a 64 MiB stack thread.
///
/// Prelude injection + parsing + execution recurse deeply on the default
/// 1 MiB stack (the CLI runs the type checker on 32 MiB for the same reason).
fn run_on_big_stack<F>(source: &str, work: F) -> Result<Outcome, String>
where
    F: FnOnce(&str) -> Result<Outcome, String> + Send,
{
    let owned = source.to_string();
    std::thread::scope(|scope| {
        let handle = std::thread::Builder::new()
            .name("x-conformance-oracle".to_string())
            .stack_size(64 * 1024 * 1024)
            .spawn_scoped(scope, || work(&owned))
            .map_err(|error| format!("cannot spawn oracle thread: {error}"))?;
        match handle.join() {
            Ok(result) => result,
            Err(_) => Err("oracle panicked".to_string()),
        }
    })
}

fn run_interpreter_on_big_stack(source: &str) -> Result<Outcome, String> {
    let stdlib_dir = find_stdlib_dir().ok_or_else(|| {
        "cannot locate library/stdlib (set X_ROOT to the repository root)".to_string()
    })?;
    let project_dir = std::env::current_dir().unwrap_or_else(|_| PathBuf::from("."));
    let session = Session::new();
    let file = FileId::new(0);
    session.set_source(file, source);
    session.set_module_loader(Arc::new(DiskModuleLoader::new(stdlib_dir, project_dir)));

    let program = match session.prepare(file) {
        Ok(program) => program,
        Err(error) => {
            return Ok(Outcome {
                exit_code: 1,
                stdout: String::new(),
                stderr: error.to_string(),
            });
        }
    };
    if let Err(error) = session.check(file) {
        return Ok(Outcome {
            exit_code: 1,
            stdout: String::new(),
            stderr: error.to_string(),
        });
    }

    let mut interpreter = Interpreter::new();
    interpreter.capture_output();
    match interpreter.run(&program) {
        Ok(exit_code) => Ok(Outcome {
            exit_code,
            stdout: String::from_utf8_lossy(&interpreter.take_captured_output()).into_owned(),
            stderr: String::new(),
        }),
        Err(error) => Ok(Outcome {
            exit_code: 1,
            stdout: String::from_utf8_lossy(&interpreter.take_captured_output()).into_owned(),
            stderr: error.to_string(),
        }),
    }
}

/// XIR oracle: lower through MIR/SSA/Perceus to XIR (the same path as
/// `x compile --emit xir`) and execute it with the reference `x-xir`
/// executor.
///
/// Cases outside the executor subset (collections, objects, externs beyond
/// print conversions, …) return `Err` from [`Oracle::run`], which callers
/// treat as "oracle cannot run this case", never as a pass.
#[derive(Clone, Copy, Debug, Default)]
pub struct XirOracle;

impl Oracle for XirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_xir_on_big_stack)
    }
}

/// Why lowering a case to XIR failed.
enum LowerFailure {
    /// The program itself failed to compile (an observable outcome).
    Compile(Outcome),
    /// The lowering pipeline could not produce XIR for this oracle.
    Unsupported(String),
}

/// Shared pipeline for XIR-consuming oracles (executor, TS emitter):
/// driver check → MIR → SSA → Perceus insertion → XIR.
fn lower_source_to_xir(source: &str) -> Result<(x_xir::Context, x_xir::Module), LowerFailure> {
    let stdlib_dir = find_stdlib_dir().ok_or_else(|| {
        LowerFailure::Unsupported(
            "cannot locate library/stdlib (set X_ROOT to the repository root)".to_string(),
        )
    })?;
    let project_dir = std::env::current_dir().unwrap_or_else(|_| PathBuf::from("."));
    let session = Session::new();
    let file = FileId::new(0);
    session.set_source(file, source);
    session.set_module_loader(Arc::new(DiskModuleLoader::new(stdlib_dir, project_dir)));

    if let Err(error) = session.check(file) {
        return Err(LowerFailure::Compile(Outcome {
            exit_code: 1,
            stdout: String::new(),
            stderr: error.to_string(),
        }));
    }
    let mir = session.mir(file).map_err(|error| {
        LowerFailure::Compile(Outcome {
            exit_code: 1,
            stdout: String::new(),
            stderr: error.to_string(),
        })
    })?;
    let ssa = x_mir::lower_mir_to_ssa(&mir)
        .map_err(|error| LowerFailure::Unsupported(error.to_string()))?;
    if let Err(errors) = x_mir::verify_ssa(&ssa) {
        return Err(LowerFailure::Unsupported(format!(
            "SSA verification failed: {errors:?}"
        )));
    }
    let insertion = x_mir::insert_perceus_ops(&ssa);
    if let Err(errors) = x_mir::verify_ssa(&insertion.module) {
        return Err(LowerFailure::Unsupported(format!(
            "SSA verification failed after Perceus: {errors:?}"
        )));
    }
    if let Err(errors) = x_mir::verify_rc(&insertion.module) {
        return Err(LowerFailure::Unsupported(format!(
            "RC verification failed: {errors:?}"
        )));
    }
    let mut context = x_xir::Context::new();
    let module = x_xir::lower_mir_module_with_ssa(&mut context, &mir, &insertion.module)
        .map_err(|error| LowerFailure::Unsupported(error.to_string()))?;
    Ok((context, module))
}

fn run_xir_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };

    let mut executor = XirExecutor::new();
    match executor.run(&mut context, &module, "main", &[]) {
        Ok(value) => {
            let exit_code = match value {
                ExecValue::Int(number) => i32::try_from(number).unwrap_or(1),
                _ => 0,
            };
            Ok(Outcome {
                exit_code,
                stdout: String::from_utf8_lossy(&executor.output).into_owned(),
                stderr: String::new(),
            })
        }
        Err(
            error @ (ExecError::UnsupportedOp(_)
            | ExecError::UnsupportedCallee(_)
            | ExecError::UnknownFunction(_)
            | ExecError::Structure(_)),
        ) => Err(error.to_string()),
        Err(error) => Ok(Outcome {
            exit_code: 1,
            stdout: String::from_utf8_lossy(&executor.output).into_owned(),
            stderr: error.to_string(),
        }),
    }
}

/// TypeScript oracle: lower to XIR, emit with the TS XIR emitter
/// (`x-codegen-typescript`), and run the result under Node.js.
///
/// The first *emitting* backend in the conformance matrix. Cases outside the
/// emitter subset, and environments without `node`, return `Err`.
#[derive(Clone, Copy, Debug, Default)]
pub struct TsXirOracle;

impl Oracle for TsXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_ts_on_big_stack)
    }
}

fn run_ts_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let script = x_codegen_typescript::xir::emit_module(&mut context, &module)
        .map_err(|error| error.to_string())?;

    let probe = std::process::Command::new("node")
        .arg("--version")
        .output()
        .map_err(|error| format!("node unavailable: {error}"))?;
    if !probe.status.success() {
        return Err("node unavailable".to_string());
    }
    let path = std::env::temp_dir().join(format!(
        "x-conformance-ts-{}-{}.js",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_or(0, |duration| duration.as_nanos())
    ));
    std::fs::write(&path, &script).map_err(|error| error.to_string())?;
    let output = std::process::Command::new("node").arg(&path).output();
    let _ = std::fs::remove_file(&path);
    let output = output.map_err(|error| format!("failed to run node: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).into_owned(),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// Python oracle (Tier2): lower to XIR, emit with the Python XIR emitter
/// (`x-codegen-python`), and run the result under Python 3 (`python`,
/// falling back to `python3`).
///
/// Cases outside the emitter subset, and environments without Python,
/// return `Err`. stdout line endings are normalized (`\r\n` -> `\n`)
/// because the Windows CRT converts them in text mode.
#[derive(Clone, Copy, Debug, Default)]
pub struct PythonXirOracle;

impl Oracle for PythonXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_python_on_big_stack)
    }
}

fn run_python_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let script = x_codegen_python::xir::emit_module(&mut context, &module)
        .map_err(|error| error.to_string())?;

    let mut interpreter: Option<String> = None;
    for candidate in ["python", "python3"] {
        if let Ok(output) = std::process::Command::new(candidate)
            .arg("--version")
            .output()
        {
            if output.status.success() {
                interpreter = Some(candidate.to_string());
                break;
            }
        }
    }
    let Some(interpreter) = interpreter else {
        return Err("python unavailable".to_string());
    };
    let path = std::env::temp_dir().join(format!(
        "x-conformance-python-{}-{}.py",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_or(0, |duration| duration.as_nanos())
    ));
    std::fs::write(&path, &script).map_err(|error| error.to_string())?;
    let output = std::process::Command::new(&interpreter).arg(&path).output();
    let _ = std::fs::remove_file(&path);
    let output = output.map_err(|error| format!("failed to run python: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// Rust oracle (Tier2): lower to XIR, emit with the Rust XIR emitter
/// (`x-codegen-rust`), compile with `rustc --edition 2021`, and run.
///
/// The emitter always synthesizes a `fn main` (an empty one when the
/// program has no `main`), so `empty_program` passes here unlike the
/// compile-to-object oracles. Cases outside the emitter subset, and
/// environments without `rustc`, return `Err`. stdout line endings are
/// normalized (`\r\n` -> `\n`) because the Windows CRT converts them in
/// text mode.
#[derive(Clone, Copy, Debug, Default)]
pub struct RustXirOracle;

impl Oracle for RustXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_rust_on_big_stack)
    }
}

fn run_rust_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let code = x_codegen_rust::xir::emit_module(&mut context, &module)
        .map_err(|error| error.to_string())?;

    let rustc_ok = std::process::Command::new("rustc")
        .arg("--version")
        .output()
        .is_ok_and(|output| output.status.success());
    if !rustc_ok {
        return Err("rustc unavailable".to_string());
    }
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos());
    let stem =
        std::env::temp_dir().join(format!("x-conformance-rust-{}-{stamp}", std::process::id()));
    let src_path = stem.with_extension("rs");
    let exe_path = stem.with_extension(if cfg!(windows) { "exe" } else { "" });
    std::fs::write(&src_path, &code).map_err(|error| error.to_string())?;
    let compiled = std::process::Command::new("rustc")
        .args(["--edition", "2021"])
        .arg(&src_path)
        .args(["-o"])
        .arg(&exe_path)
        .output();
    let compiled = match compiled {
        Ok(compiled) => compiled,
        Err(error) => {
            let _ = std::fs::remove_file(&src_path);
            return Err(format!("failed to run rustc: {error}"));
        }
    };
    if !compiled.status.success() {
        let _ = std::fs::remove_file(&src_path);
        let _ = std::fs::remove_file(&exe_path);
        return Err(format!(
            "rustc failed: {}",
            String::from_utf8_lossy(&compiled.stderr).trim()
        ));
    }
    let output = std::process::Command::new(&exe_path).output();
    let _ = std::fs::remove_file(&src_path);
    let _ = std::fs::remove_file(&exe_path);
    let output = output.map_err(|error| format!("failed to run rust binary: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// C oracle (Tier2): lower to XIR, emit with the C XIR emitter
/// (`x-codegen-c`), compile with `zig cc`, and run.
///
/// The emitter always synthesizes a `main` (a trivial one when the
/// program has no `main`), so `empty_program` passes here unlike the
/// compile-to-object oracles. Runtime traps exit 1 via the runtime's
/// `_xdie`. Cases outside the emitter subset, environments without
/// `zig`, and `zig cc` failures return `Err` (counted as skipped; the
/// suite gate's supported-count floor guards the subset). stdout line
/// endings are normalized (`\r\n` -> `\n`) because the Windows CRT
/// converts them in text mode.
#[derive(Clone, Copy, Debug, Default)]
pub struct CXirOracle;

impl Oracle for CXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_c_on_big_stack)
    }
}

fn run_c_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let code =
        x_codegen_c::xir::emit_module(&mut context, &module).map_err(|error| error.to_string())?;

    let zig_ok = std::process::Command::new("zig")
        .arg("version")
        .output()
        .is_ok_and(|output| output.status.success());
    if !zig_ok {
        return Err("zig unavailable".to_string());
    }
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos());
    let stem = std::env::temp_dir().join(format!("x-conformance-c-{}-{stamp}", std::process::id()));
    let src_path = stem.with_extension("c");
    let exe_path = stem.with_extension(if cfg!(windows) { "exe" } else { "" });
    std::fs::write(&src_path, &code).map_err(|error| error.to_string())?;
    let compiled = std::process::Command::new("zig")
        .args([
            "cc",
            &src_path.to_string_lossy(),
            "-o",
            &exe_path.to_string_lossy(),
            "-lm",
        ])
        .output();
    let compiled = match compiled {
        Ok(compiled) => compiled,
        Err(error) => {
            let _ = std::fs::remove_file(&src_path);
            return Err(format!("failed to run zig cc: {error}"));
        }
    };
    if !compiled.status.success() {
        let _ = std::fs::remove_file(&src_path);
        let _ = std::fs::remove_file(&exe_path);
        return Err(format!(
            "zig cc failed: {}",
            String::from_utf8_lossy(&compiled.stderr).trim()
        ));
    }
    let output = std::process::Command::new(&exe_path).output();
    let _ = std::fs::remove_file(&src_path);
    let _ = std::fs::remove_file(&exe_path);
    let output = output.map_err(|error| format!("failed to run C binary: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// Java oracle (Tier2): lower to XIR, emit with the Java XIR emitter
/// (`x-codegen-java`), compile with `javac -encoding UTF-8`, and run.
///
/// The emitter always synthesizes a `main` (a trivial one when the
/// program has no `main`), so `empty_program` passes here unlike the
/// compile-to-object oracles. Runtime traps throw out of `main`, which
/// the JVM reports with exit code 1. Cases outside the emitter subset,
/// environments without `javac`, and `javac` failures return `Err`
/// (counted as skipped; the suite gate's supported-count floor guards
/// the subset). stdout line endings are normalized (`\r\n` -> `\n`)
/// because the Windows CRT converts them in text mode.
#[derive(Clone, Copy, Debug, Default)]
pub struct JavaXirOracle;

impl Oracle for JavaXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_java_on_big_stack)
    }
}

fn run_java_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let code = x_codegen_java::xir::emit_module(&mut context, &module)
        .map_err(|error| error.to_string())?;

    let javac_ok = std::process::Command::new("javac")
        .arg("-version")
        .output()
        .is_ok_and(|output| output.status.success());
    if !javac_ok {
        return Err("javac unavailable".to_string());
    }
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos());
    let dir =
        std::env::temp_dir().join(format!("x-conformance-java-{}-{stamp}", std::process::id()));
    std::fs::create_dir_all(&dir).map_err(|error| error.to_string())?;
    let cleanup = |dir: &std::path::Path| {
        let _ = std::fs::remove_dir_all(dir);
    };
    let src_path = dir.join("Main.java");
    if let Err(error) = std::fs::write(&src_path, &code) {
        cleanup(&dir);
        return Err(error.to_string());
    }
    let compiled = std::process::Command::new("javac")
        .args(["-encoding", "UTF-8", "-d"])
        .arg(&dir)
        .arg(&src_path)
        .output();
    let compiled = match compiled {
        Ok(compiled) => compiled,
        Err(error) => {
            cleanup(&dir);
            return Err(format!("failed to run javac: {error}"));
        }
    };
    if !compiled.status.success() {
        let stderr = String::from_utf8_lossy(&compiled.stderr).trim().to_string();
        cleanup(&dir);
        return Err(format!("javac failed: {stderr}"));
    }
    let output = std::process::Command::new("java")
        .args(["-cp"])
        .arg(&dir)
        .arg("Main")
        .output();
    cleanup(&dir);
    let output = output.map_err(|error| format!("failed to run java: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// C# oracle: lower to XIR, emit with the C# XIR emitter
/// (`x-codegen-csharp`), build with `dotnet build`, and run the dll.
///
/// The emitter always synthesizes a `Main` (a trivial one when the
/// program has no `main`), so `empty_program` passes here unlike the
/// compile-to-object oracles. Runtime traps are caught by the
/// generated `Main` and exit 1. File-based `dotnet run Program.cs`
/// is deliberately not used: restore warnings pollute stdout. A
/// scaffold csproj is written beside `Program.cs` and built with the
/// exit code checked (build chatter discarded); the dll is then run
/// directly. Cases outside the emitter subset, environments without
/// `dotnet`, and build failures return `Err` (counted as skipped; the
/// suite gate's supported-count floor guards the subset). stdout line
/// endings are normalized (`\r\n` -> `\n`).
#[derive(Clone, Copy, Debug, Default)]
pub struct CsharpXirOracle;

impl Oracle for CsharpXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_csharp_on_big_stack)
    }
}

fn run_csharp_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let code = x_codegen_csharp::xir::emit_module(&mut context, &module)
        .map_err(|error| error.to_string())?;

    let version = std::process::Command::new("dotnet")
        .arg("--version")
        .output();
    let version = match version {
        Ok(version) if version.status.success() => version,
        _ => return Err("dotnet unavailable".to_string()),
    };
    let version_text = String::from_utf8_lossy(&version.stdout);
    let Some(major) = version_text
        .trim()
        .split('.')
        .next()
        .and_then(|head| head.trim().parse::<u64>().ok())
    else {
        return Err("dotnet unavailable".to_string());
    };
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos());
    let dir = std::env::temp_dir().join(format!(
        "x-conformance-csharp-{}-{stamp}",
        std::process::id()
    ));
    std::fs::create_dir_all(&dir).map_err(|error| error.to_string())?;
    let cleanup = |dir: &std::path::Path| {
        let _ = std::fs::remove_dir_all(dir);
    };
    let csproj = format!(
        "<Project Sdk=\"Microsoft.NET.Sdk\">\n  <PropertyGroup>\n    <OutputType>Exe</OutputType>\n    <TargetFramework>net{major}.0</TargetFramework>\n    <ImplicitUsings>disable</ImplicitUsings>\n    <Nullable>disable</Nullable>\n    <AssemblyName>XConformanceApp</AssemblyName>\n  </PropertyGroup>\n</Project>\n"
    );
    let writes = std::fs::write(dir.join("Program.cs"), &code)
        .and_then(|()| std::fs::write(dir.join("XConformanceApp.csproj"), csproj));
    if let Err(error) = writes {
        cleanup(&dir);
        return Err(error.to_string());
    }
    let out_dir = dir.join("out");
    let built = std::process::Command::new("dotnet")
        .args(["build", "--nologo", "-v", "q", "-p:NuGetAudit=false"])
        .arg(&dir)
        .arg("-o")
        .arg(&out_dir)
        .output();
    let built = match built {
        Ok(built) => built,
        Err(error) => {
            cleanup(&dir);
            return Err(format!("failed to run dotnet build: {error}"));
        }
    };
    if !built.status.success() {
        let stdout = String::from_utf8_lossy(&built.stdout).trim().to_string();
        let stderr = String::from_utf8_lossy(&built.stderr).trim().to_string();
        cleanup(&dir);
        return Err(format!("dotnet build failed: {stdout} {stderr}"));
    }
    let output = std::process::Command::new("dotnet")
        .arg(out_dir.join("XConformanceApp.dll"))
        .output();
    cleanup(&dir);
    let output = output.map_err(|error| format!("failed to run dotnet app: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// Swift oracle: lower to XIR, emit with the Swift XIR emitter
/// (`x-codegen-swift`), compile with `swiftc`, and run.
///
/// The emitter always synthesizes entry code (a no-op when the
/// program has no `main`), so `empty_program` passes here unlike the
/// compile-to-object oracles. Runtime traps report to stderr and exit
/// 1 from the generated `_xdie`. Cases outside the emitter subset,
/// environments without `swiftc`, and compile failures return `Err`
/// (counted as skipped; the suite gate's supported-count floor guards
/// the subset). stdout line endings are normalized (`\r\n` -> `\n`).
#[derive(Clone, Copy, Debug, Default)]
pub struct SwiftXirOracle;

impl Oracle for SwiftXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_swift_on_big_stack)
    }
}

fn run_swift_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let code = x_codegen_swift::xir::emit_module(&mut context, &module)
        .map_err(|error| error.to_string())?;

    let swiftc_ok = std::process::Command::new("swiftc")
        .arg("--version")
        .output()
        .is_ok_and(|output| output.status.success());
    if !swiftc_ok {
        return Err("swiftc unavailable".to_string());
    }
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos());
    let dir = std::env::temp_dir().join(format!(
        "x-conformance-swift-{}-{stamp}",
        std::process::id()
    ));
    std::fs::create_dir_all(&dir).map_err(|error| error.to_string())?;
    let cleanup = |dir: &std::path::Path| {
        let _ = std::fs::remove_dir_all(dir);
    };
    let src_path = dir.join("main.swift");
    if let Err(error) = std::fs::write(&src_path, &code) {
        cleanup(&dir);
        return Err(error.to_string());
    }
    let exe = dir.join("app");
    let compiled = std::process::Command::new("swiftc")
        .arg(&src_path)
        .arg("-o")
        .arg(&exe)
        .output();
    let compiled = match compiled {
        Ok(compiled) => compiled,
        Err(error) => {
            cleanup(&dir);
            return Err(format!("failed to run swiftc: {error}"));
        }
    };
    if !compiled.status.success() {
        let stderr = String::from_utf8_lossy(&compiled.stderr).trim().to_string();
        cleanup(&dir);
        return Err(format!("swiftc failed: {stderr}"));
    }
    // Windows swiftc appends `.exe` to the output name.
    let exe = if exe.exists() {
        exe
    } else {
        dir.join("app.exe")
    };
    let output = std::process::Command::new(&exe).output();
    cleanup(&dir);
    let output = output.map_err(|error| format!("failed to run compiled app: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// Erlang oracle: lower to XIR, emit with the Erlang XIR emitter
/// (`x-codegen-erlang`), compile with `erlc`, and run.
///
/// The emitter always synthesizes `main/0` (a trivial one when the
/// program has no `main`), so `empty_program` passes here unlike the
/// compile-to-object oracles. Runtime traps throw out of the
/// generated code and are caught by `main/0`, which halts 1. Cases
/// outside the emitter subset, environments without `erlc`, and
/// compile failures return `Err` (counted as skipped; the suite
/// gate's supported-count floor guards the subset). stdout line
/// endings are normalized (`\r\n` -> `\n`).
#[derive(Clone, Copy, Debug, Default)]
pub struct ErlangXirOracle;

impl Oracle for ErlangXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_erlang_on_big_stack)
    }
}

fn run_erlang_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let code = x_codegen_erlang::xir::emit_module(&mut context, &module)
        .map_err(|error| error.to_string())?;

    // Spawn failure (no erlc on PATH) is the unavailable signal;
    // `erlc -version` output/status varies across OTP releases.
    let probe = std::process::Command::new("erlc").arg("-version").output();
    if probe.is_err() {
        return Err("erlc unavailable".to_string());
    }
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos());
    let dir = std::env::temp_dir().join(format!(
        "x-conformance-erlang-{}-{stamp}",
        std::process::id()
    ));
    std::fs::create_dir_all(&dir).map_err(|error| error.to_string())?;
    let cleanup = |dir: &std::path::Path| {
        let _ = std::fs::remove_dir_all(dir);
    };
    let src_path = dir.join("main.erl");
    if let Err(error) = std::fs::write(&src_path, &code) {
        cleanup(&dir);
        return Err(error.to_string());
    }
    let compiled = std::process::Command::new("erlc")
        .arg("-o")
        .arg(&dir)
        .arg(&src_path)
        .output();
    let compiled = match compiled {
        Ok(compiled) => compiled,
        Err(error) => {
            cleanup(&dir);
            return Err(format!("failed to run erlc: {error}"));
        }
    };
    if !compiled.status.success() {
        let stderr = String::from_utf8_lossy(&compiled.stderr).trim().to_string();
        cleanup(&dir);
        return Err(format!("erlc failed: {stderr}"));
    }
    let output = std::process::Command::new("erl")
        .args(["-noshell", "-pa"])
        .arg(&dir)
        .args(["-s", "main", "main"])
        .output();
    cleanup(&dir);
    let output = output.map_err(|error| format!("failed to run erl: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// Zig oracle: lower to XIR, emit with the Zig XIR emitter
/// (`x-codegen-zig`), and run the result with `zig run`.
///
/// The first Tier1 backend in the conformance matrix. Cases outside the
/// emitter subset, and environments without `zig`, return `Err`.
#[derive(Clone, Copy, Debug, Default)]
pub struct ZigXirOracle;

impl Oracle for ZigXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_zig_on_big_stack)
    }
}

fn run_zig_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let script = x_codegen_zig::xir::emit_module(&mut context, &module)
        .map_err(|error| error.to_string())?;

    let probe = std::process::Command::new("zig")
        .arg("version")
        .output()
        .map_err(|error| format!("zig unavailable: {error}"))?;
    if !probe.status.success() {
        return Err("zig unavailable".to_string());
    }
    let path = std::env::temp_dir().join(format!(
        "x-conformance-zig-{}-{}.zig",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_or(0, |duration| duration.as_nanos())
    ));
    std::fs::write(&path, &script).map_err(|error| error.to_string())?;
    let output = std::process::Command::new("zig")
        .arg("run")
        .arg(&path)
        .output();
    let _ = std::fs::remove_file(&path);
    let output = output.map_err(|error| format!("failed to run zig: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).into_owned(),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// Native oracle: lower to XIR, emit with the native XIR emitter
/// (`x-codegen-native`), link with `zig cc`, and run the executable.
///
/// Cases outside the emitter subset, and environments without `zig`,
/// return `Err`. stdout line endings are normalized (`\r\n` -> `\n`)
/// because the Windows CRT converts them in text mode.
#[derive(Clone, Copy, Debug, Default)]
pub struct NativeXirOracle;

impl Oracle for NativeXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_native_on_big_stack)
    }
}

fn run_native_on_big_stack(source: &str) -> Result<Outcome, String> {
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    let config = if cfg!(target_os = "windows") {
        x_codegen_native::xir::NativeXirConfig::x86_64_windows()
    } else {
        x_codegen_native::xir::NativeXirConfig::x86_64_linux()
    };
    let bytes = x_codegen_native::xir::emit_object_bytes(&mut context, &module, &config)
        .map_err(|error| error.to_string())?;

    let probe = std::process::Command::new("zig")
        .arg("version")
        .output()
        .map_err(|error| format!("zig unavailable: {error}"))?;
    if !probe.status.success() {
        return Err("zig unavailable".to_string());
    }
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos());
    let is_windows = cfg!(target_os = "windows");
    let obj_path = std::env::temp_dir().join(format!(
        "x-conformance-native-{}-{}.{}",
        std::process::id(),
        stamp,
        if is_windows { "obj" } else { "o" }
    ));
    let exe_path = std::env::temp_dir().join(format!(
        "x-conformance-native-{}-{}{}",
        std::process::id(),
        stamp,
        if is_windows { ".exe" } else { "" }
    ));
    std::fs::write(&obj_path, &bytes).map_err(|error| error.to_string())?;
    let linked = std::process::Command::new("zig")
        .args(["cc"])
        .arg(&obj_path)
        .args(["-o", &exe_path.to_string_lossy()])
        .output();
    let linked = match linked {
        Ok(output) if output.status.success() => output,
        Ok(output) => {
            let _ = std::fs::remove_file(&obj_path);
            return Err(format!(
                "failed to link with zig cc: {}",
                String::from_utf8_lossy(&output.stderr)
            ));
        }
        Err(error) => {
            let _ = std::fs::remove_file(&obj_path);
            return Err(format!("failed to run zig cc: {error}"));
        }
    };
    let _ = linked;
    let output = std::process::Command::new(&exe_path).output();
    let _ = std::fs::remove_file(&obj_path);
    let _ = std::fs::remove_file(&exe_path);
    let output = output.map_err(|error| format!("failed to run executable: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// LLVM oracle: lower to XIR, emit LLVM IR text (`x-codegen-llvm`), compile
/// and link it with `zig cc` (whose bundled clang accepts `.ll` input), and
/// run the executable. No clang/lli installation is required.
///
/// Cases outside the emitter subset, x86_64-only host mismatches, and
/// environments without `zig` return `Err`. stdout line endings are
/// normalized (`\r\n` -> `\n`) like the native oracle.
#[derive(Clone, Copy, Debug, Default)]
pub struct LlvmXirOracle;

impl Oracle for LlvmXirOracle {
    fn run(&self, source: &str) -> Result<Outcome, String> {
        run_on_big_stack(source, run_llvm_on_big_stack)
    }
}

fn run_llvm_on_big_stack(source: &str) -> Result<Outcome, String> {
    if !cfg!(target_arch = "x86_64") {
        return Err("LLVM oracle: x86_64 host only".to_string());
    }
    let (mut context, module) = match lower_source_to_xir(source) {
        Ok(pair) => pair,
        Err(LowerFailure::Compile(outcome)) => return Ok(outcome),
        Err(LowerFailure::Unsupported(message)) => return Err(message),
    };
    // Library-style modules without `main` cannot link an executable; match
    // the native oracle's hard-error skip instead of failing at link time.
    let has_main = module.ops.iter().any(|op| {
        !op.regions.is_empty()
            && op.attrs.iter().any(|(key, value)| {
                context.resolve(key) == Some("sym")
                    && matches!(value, x_xir::AttrValue::Symbol(sym) if context.resolve(*sym) == Some("main"))
            })
    });
    if !has_main {
        return Err("no main function".to_string());
    }
    let text = x_codegen_llvm::xir::emit_module(&mut context, &module)
        .map_err(|error| error.to_string())?;

    let probe = std::process::Command::new("zig")
        .arg("version")
        .output()
        .map_err(|error| format!("zig unavailable: {error}"))?;
    if !probe.status.success() {
        return Err("zig unavailable".to_string());
    }
    let stamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |duration| duration.as_nanos());
    let is_windows = cfg!(target_os = "windows");
    let ll_path = std::env::temp_dir().join(format!(
        "x-conformance-llvm-{}-{}.ll",
        std::process::id(),
        stamp
    ));
    let exe_path = std::env::temp_dir().join(format!(
        "x-conformance-llvm-{}-{}{}",
        std::process::id(),
        stamp,
        if is_windows { ".exe" } else { "" }
    ));
    std::fs::write(&ll_path, &text).map_err(|error| error.to_string())?;
    let host_target = if is_windows {
        "x86_64-windows-gnu"
    } else {
        "x86_64-linux-gnu"
    };
    let linked = std::process::Command::new("zig")
        .args(["cc", "-target", host_target])
        .arg(&ll_path)
        .args(["-o", &exe_path.to_string_lossy()])
        .output();
    let linked = match linked {
        Ok(output) if output.status.success() => output,
        Ok(output) => {
            let _ = std::fs::remove_file(&ll_path);
            return Err(format!(
                "failed to compile LLVM IR with zig cc: {}",
                String::from_utf8_lossy(&output.stderr)
            ));
        }
        Err(error) => {
            let _ = std::fs::remove_file(&ll_path);
            return Err(format!("failed to run zig cc: {error}"));
        }
    };
    let _ = linked;
    let output = std::process::Command::new(&exe_path).output();
    let _ = std::fs::remove_file(&ll_path);
    let _ = std::fs::remove_file(&exe_path);
    let output = output.map_err(|error| format!("failed to run executable: {error}"))?;
    Ok(Outcome {
        exit_code: output.status.code().unwrap_or(1),
        stdout: String::from_utf8_lossy(&output.stdout).replace("\r\n", "\n"),
        stderr: String::from_utf8_lossy(&output.stderr).into_owned(),
    })
}

/// One failed expectation.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Mismatch {
    /// Field that failed (`exit_code`, `stdout`, `stderr`).
    pub field: &'static str,
    /// Expected value.
    pub expected: String,
    /// Actual value.
    pub actual: String,
}

/// Case outcome.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum CaseStatus {
    /// All expectations matched.
    Passed,
    /// At least one expectation failed.
    Failed,
    /// The oracle could not run the case.
    Error(String),
}

/// Result of one case.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CaseResult {
    /// Case id.
    pub id: String,
    /// Source path.
    pub path: PathBuf,
    /// Passed/failed/oracle error.
    pub status: CaseStatus,
    /// Failed expectations.
    pub mismatches: Vec<Mismatch>,
    /// Runner output, when available.
    pub outcome: Option<Outcome>,
}

/// Runs one case and compares it with its expectations.
pub fn run_case<O: Oracle>(loaded: &LoadedCase, oracle: &O) -> CaseResult {
    match oracle.run(&loaded.case.source) {
        Ok(outcome) => {
            let mismatches = compare(&loaded.case, &outcome);
            CaseResult {
                id: loaded.case.id.clone(),
                path: loaded.path.clone(),
                status: if mismatches.is_empty() {
                    CaseStatus::Passed
                } else {
                    CaseStatus::Failed
                },
                mismatches,
                outcome: Some(outcome),
            }
        }
        Err(message) => CaseResult {
            id: loaded.case.id.clone(),
            path: loaded.path.clone(),
            status: CaseStatus::Error(message),
            mismatches: Vec::new(),
            outcome: None,
        },
    }
}

/// Compares one outcome with a case's expectations.
#[must_use]
pub fn compare(case: &Case, outcome: &Outcome) -> Vec<Mismatch> {
    let mut mismatches = Vec::new();
    if case.exit_code != outcome.exit_code {
        mismatches.push(Mismatch {
            field: "exit_code",
            expected: case.exit_code.to_string(),
            actual: outcome.exit_code.to_string(),
        });
    }
    if let Some(stdout) = &case.stdout {
        if stdout != &outcome.stdout {
            mismatches.push(Mismatch {
                field: "stdout",
                expected: stdout.clone(),
                actual: outcome.stdout.clone(),
            });
        }
    }
    for needle in &case.stderr_contains {
        if !outcome.stderr.contains(needle) {
            mismatches.push(Mismatch {
                field: "stderr",
                expected: format!("contains {needle:?}"),
                actual: outcome.stderr.clone(),
            });
        }
    }
    mismatches
}

#[cfg(test)]
mod tests {
    use super::*;

    fn example_case() -> Case {
        Case {
            id: "core/add".to_string(),
            source: "function main() { print(1 + 2) }".to_string(),
            exit_code: 0,
            stdout: Some("3\n".to_string()),
            stderr_contains: Vec::new(),
            tier1: vec!["native".to_string()],
            tier2: Vec::new(),
            spec: Some("SPEC 4.2".to_string()),
            tier: Some("core".to_string()),
        }
    }

    #[test]
    fn parses_the_documented_case_shape() {
        let case = Case::parse(
            Path::new("add.toml"),
            r#"
[case]
id = "core/add"
source = """
function main() {
    print(1 + 2)
}
"""
stdout = "3\n"
exit_code = 0
stderr_contains = []

[targets]
tier1 = ["native", "zig", "llvm"]
tier2 = ["c", "js"]
"#,
        )
        .expect("valid case");

        assert_eq!(case.id, "core/add");
        assert_eq!(case.exit_code, 0);
        assert_eq!(case.stdout.as_deref(), Some("3\n"));
        assert_eq!(case.tier1, vec!["native", "zig", "llvm"]);
        assert_eq!(case.tier2, vec!["c", "js"]);
    }

    #[test]
    fn rejects_unknown_keys() {
        let error = Case::parse(
            Path::new("bad.toml"),
            "[case]\nsource = \"1\"\nexitcode = 1\n",
        )
        .expect_err("typo rejected");
        assert_eq!(
            error,
            CaseError::Unknown {
                path: PathBuf::from("bad.toml"),
                name: "case.exitcode".to_string(),
            }
        );
    }

    #[test]
    fn compare_reports_each_field() {
        let case = Case {
            stderr_contains: vec!["除以零".to_string()],
            exit_code: 1,
            stdout: Some(String::new()),
            ..example_case()
        };
        let outcome = Outcome {
            exit_code: 0,
            stdout: "3\n".to_string(),
            stderr: "other".to_string(),
        };
        let mismatches = compare(&case, &outcome);
        assert_eq!(mismatches.len(), 3);
        assert_eq!(mismatches[0].field, "exit_code");
        assert_eq!(mismatches[1].field, "stdout");
        assert_eq!(mismatches[2].field, "stderr");
    }

    #[test]
    fn filter_uses_star_and_question_mark() {
        assert!(matches_filter("core/arith/add", "core/*"));
        assert!(matches_filter("core/arith/add", "core/arith/a?d"));
        assert!(!matches_filter("stdlib/list", "core/*"));
    }

    #[test]
    fn interpreter_oracle_captures_stdout_and_exit_code() {
        let oracle = InterpreterOracle;
        let outcome = oracle
            .run("function main() {\n    print(1 + 2)\n    return 0\n}\n")
            .expect("oracle runs");
        assert_eq!(outcome.stdout, "3\n");
        assert_eq!(outcome.exit_code, 0);
        assert!(outcome.stderr.is_empty(), "stderr: {}", outcome.stderr);
    }
}

//! XCA2 compiler driver.
//!
//! [`Session`] owns a [`QueryDb`] and exposes the compilation pipeline as
//! memoized queries:
//!
//! ```text
//! SourceText -> ParseQuery -> PreparedQuery -> TypeCheckQuery -> HirQuery -> MirQuery
//!            -> SsaQuery -> PerceusInsertionQuery -> LirQuery
//! ```
//!
//! `LirQuery` de-lowers the Perceus-inserted SSA back to MIR before lowering to
//! LIR, so dup/drop/reuse operations reach every backend.
//!
//! [`PreparedQuery`] expands `import` declarations and injects the standard
//! prelude through a [`ModuleLoader`]; without a configured loader it is the
//! identity and the chain reduces to the raw file pipeline.
//!
//! Every stage reads its inputs only through the query engine, so editing one
//! file invalidates that file's chain and leaves untouched files backdated
//! without recomputation. The driver is the intended entry point for the CLI,
//! the language server, and tests; callers should not re-implement the
//! pipeline with direct stage calls.
//!
//! This crate intentionally exposes stage outputs as `Arc`s. The underlying IR
//! types are plain data, but stage boundaries are shared across threads (the
//! language server and parallel checks), and cloning whole IR trees per request
//! would dominate compile times on incremental edits.

mod disk;
mod prepare;
pub mod symbols;
pub mod types;

use std::fmt;
use std::sync::Arc;

use x_base::{CancellationToken, FileId, Span};
use x_hir::Hir;
use x_lir::Program as LirProgram;
use x_mir::MirModule;
use x_parser::ast::Program;
use x_parser::errors::ParseError;
use x_parser::parser::XParser;
use x_query::{QueryCx, QueryDb, QueryDef, QueryError, QueryStats, Revision};
use x_typechecker::TypeEnv;

pub use disk::DiskModuleLoader;
pub use prepare::ModuleLoader;
pub use symbols::{SymbolDefinition, SymbolIndex, SymbolKind, SymbolOccurrence};

/// Source text of a file.
///
/// This is an input query: [`SourceText::compute`] never runs in practice
/// because the driver writes the value with [`QueryDb::set_input`].
#[derive(Debug)]
pub struct SourceText;

impl QueryDef for SourceText {
    type Key = FileId;
    type Value = Arc<str>;
    const NAME: &'static str = "source_text";

    fn compute(_cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        Err(QueryError::Compute(format!(
            "source text for {key} was not set"
        )))
    }
}

/// Structured parse failure, retained as query data so diagnostics are
/// memoized and the language server does not need to re-parse.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ParseFailure {
    /// Rendered parser message.
    pub message: String,
    /// Source range, when the parser could attribute one.
    pub span: Option<Span>,
}

/// Result of parsing a file.
///
/// Exactly one of `program` and `failure` is set. Modeling failure as data
/// keeps the query cacheable; callers that want a `Result` use
/// [`Session::parse`].
#[derive(Clone, Debug)]
pub struct ParseOutcome {
    /// Parsed program, if parsing succeeded.
    pub program: Option<Arc<Program>>,
    /// Structured failure, if parsing failed.
    pub failure: Option<Arc<ParseFailure>>,
}

fn parse_failure_error(outcome: &ParseOutcome) -> QueryError {
    QueryError::Compute(outcome.failure.as_ref().map_or_else(
        || "parse produced neither a program nor a failure".to_string(),
        |failure| failure.message.clone(),
    ))
}

/// Parsed abstract syntax tree of a file.
#[derive(Debug)]
pub struct ParseQuery;

impl QueryDef for ParseQuery {
    type Key = FileId;
    type Value = Arc<ParseOutcome>;
    const NAME: &'static str = "parse";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let text = cx.query::<SourceText>(*key)?;
        let outcome = match XParser::with_cancel(cx.cancellation_token()).parse(&text) {
            Ok(program) => ParseOutcome {
                program: Some(Arc::new(program)),
                failure: None,
            },
            Err(ParseError::Cancelled) => return Err(QueryError::Cancelled),
            Err(error) => ParseOutcome {
                program: None,
                failure: Some(Arc::new(ParseFailure {
                    message: error.to_string(),
                    span: error.span().map(|span| Span::new(span.start, span.end)),
                })),
            },
        };
        Ok(Arc::new(outcome))
    }
}

/// Lossless syntax tree of a file (token tree, trivia preserved).
///
/// This is the M2 syntax-layer query. The tree keeps every byte and also
/// exposes a grammar-level structure ([`SyntaxStructureQuery`]); tools ask the
/// session instead of lexing themselves.
#[derive(Debug)]
pub struct SyntaxTreeQuery;

impl QueryDef for SyntaxTreeQuery {
    type Key = FileId;
    type Value = Arc<x_syntax::SyntaxTree>;
    const NAME: &'static str = "syntax_tree";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let text = cx.query::<SourceText>(*key)?;
        Ok(Arc::new(x_syntax::SyntaxTree::parse(Arc::clone(&text))))
    }
}

/// Grammar-level structure (declarations, blocks, statements, expressions)
/// derived from the lossless tree.
#[derive(Debug)]
pub struct SyntaxStructureQuery;

impl QueryDef for SyntaxStructureQuery {
    type Key = FileId;
    type Value = Arc<x_syntax::SyntaxStructure>;
    const NAME: &'static str = "syntax_structure";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let tree = cx.query::<SyntaxTreeQuery>(*key)?;
        Ok(Arc::new(tree.structure()))
    }
}

/// Default loader: preparation disabled, the raw AST is used as-is.
#[derive(Debug)]
struct NoLoader;

impl ModuleLoader for NoLoader {
    fn is_enabled(&self) -> bool {
        false
    }

    fn load_module(&self, _module_path: &str) -> Result<Option<Arc<str>>, String> {
        Ok(None)
    }

    fn load_prelude(&self) -> Result<Arc<str>, String> {
        Err("no module loader configured".to_string())
    }
}

/// The session's module loader.
#[derive(Debug)]
struct ModuleLoaderQuery;

impl QueryDef for ModuleLoaderQuery {
    type Key = ();
    type Value = Arc<dyn ModuleLoader>;
    const NAME: &'static str = "module_loader";

    fn compute(_cx: &QueryCx<'_>, _key: &Self::Key) -> Result<Self::Value, QueryError> {
        Ok(Arc::new(NoLoader))
    }
}

/// The session's crate name, used as the identity inside `.xif` interfaces.
#[derive(Debug)]
struct CrateNameQuery;

impl QueryDef for CrateNameQuery {
    type Key = ();
    type Value = Arc<str>;
    const NAME: &'static str = "crate_name";

    fn compute(_cx: &QueryCx<'_>, _key: &Self::Key) -> Result<Self::Value, QueryError> {
        Ok(Arc::from("main"))
    }
}

/// Identity of a module source inside the session.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
enum ModuleKey {
    /// The automatically injected standard prelude.
    Prelude,
    /// A module referenced by an `import` declaration.
    Module(String),
}

/// Source text of a module or the prelude.
///
/// Kept as a separate query so a file watcher can replace one module's text
/// (via [`Session::set_module_source`]) without invalidating unrelated files.
#[derive(Debug)]
struct ModuleTextQuery;

impl QueryDef for ModuleTextQuery {
    type Key = ModuleKey;
    type Value = Arc<str>;
    const NAME: &'static str = "module_text";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let loader = cx.query::<ModuleLoaderQuery>(())?;
        match key {
            ModuleKey::Prelude => loader.load_prelude().map_err(QueryError::Compute),
            ModuleKey::Module(module_path) => loader
                .load_module(module_path)
                .map_err(QueryError::Compute)?
                .ok_or_else(|| {
                    QueryError::Compute(format!("cannot resolve module: {module_path}"))
                }),
        }
    }
}

#[derive(Clone, Debug)]
struct ModuleParseOutcome {
    program: Option<Arc<Program>>,
    failure: Option<String>,
}

/// Parsed module, cached once per session and shared by every importer.
#[derive(Debug)]
struct ModuleParseQuery;

impl QueryDef for ModuleParseQuery {
    type Key = ModuleKey;
    type Value = Arc<ModuleParseOutcome>;
    const NAME: &'static str = "module_parse";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let text = cx.query::<ModuleTextQuery>(key.clone())?;
        let outcome = match XParser::with_cancel(cx.cancellation_token()).parse(&text) {
            Ok(program) => ModuleParseOutcome {
                program: Some(Arc::new(program)),
                failure: None,
            },
            Err(ParseError::Cancelled) => return Err(QueryError::Cancelled),
            Err(error) => ModuleParseOutcome {
                program: None,
                failure: Some(error.to_string()),
            },
        };
        Ok(Arc::new(outcome))
    }
}

/// Adapter that lets the pure preparation algorithm read parsed modules from
/// the query graph instead of touching the filesystem directly.
struct QueryModuleProvider<'cx, 'db> {
    cx: &'cx QueryCx<'db>,
}

impl QueryModuleProvider<'_, '_> {
    fn program(&self, key: ModuleKey) -> Result<Program, String> {
        let label = format!("{key:?}");
        let outcome = self
            .cx
            .query::<ModuleParseQuery>(key)
            .map_err(|error| error.to_string())?;
        match (&outcome.program, &outcome.failure) {
            (Some(program), _) => Ok((**program).clone()),
            (None, Some(failure)) => Err(failure.clone()),
            _ => Err(format!(
                "module {label} produced neither a program nor a failure"
            )),
        }
    }
}

impl prepare::ModuleProvider for QueryModuleProvider<'_, '_> {
    fn module(&self, module_path: &str) -> Result<Program, String> {
        self.program(ModuleKey::Module(module_path.to_string()))
    }

    fn prelude(&self) -> Result<Program, String> {
        self.program(ModuleKey::Prelude)
    }
}

/// Program after import expansion and standard prelude injection.
///
/// This is the AST that type checking, HIR lowering, and every later stage
/// consume. With no module loader configured it equals [`ParseQuery`].
#[derive(Debug)]
pub struct PreparedQuery;

impl QueryDef for PreparedQuery {
    type Key = FileId;
    type Value = Arc<Program>;
    const NAME: &'static str = "prepare";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let outcome = cx.query::<ParseQuery>(*key)?;
        let ast = outcome
            .program
            .as_ref()
            .ok_or_else(|| parse_failure_error(&outcome))?;
        let loader = cx.query::<ModuleLoaderQuery>(())?;
        if !loader.is_enabled() {
            return Ok(ast.clone());
        }

        let provider = QueryModuleProvider { cx };
        match prepare::prepare_program((**ast).clone(), &provider) {
            Ok(program) => Ok(Arc::new(program)),
            Err(error) => {
                // Module parsing polls the same token; a cancelled nested query
                // surfaces here as a plain string, so re-check before blaming
                // the user's imports.
                cx.check_cancelled()?;
                Err(QueryError::Compute(error))
            }
        }
    }
}

/// Public interface (`.xif` M2 skeleton) of a file.
///
/// The query reads the file's own syntax tree, not the prepared program:
/// imported modules and the prelude are separate crates and must not leak
/// their declarations into this crate's interface. Signature types are stored
/// as lossless [`x_xif::TypeRepr`] trees, so decoding reproduces the original
/// AST type exactly. Bodies, layouts, instances, and cross-crate invalidation
/// arrive in later milestones; this query establishes the deterministic,
/// versioned shape.
#[derive(Debug)]
pub struct InterfaceQuery;

impl QueryDef for InterfaceQuery {
    type Key = FileId;
    type Value = Arc<x_xif::Interface>;
    const NAME: &'static str = "interface";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let outcome = cx.query::<ParseQuery>(*key)?;
        let ast = outcome
            .program
            .as_ref()
            .ok_or_else(|| parse_failure_error(&outcome))?;
        let crate_name = cx.query::<CrateNameQuery>(())?;
        Ok(Arc::new(interface_from_program(&crate_name, ast)))
    }
}

fn interface_from_program(crate_name: &str, program: &Program) -> x_xif::Interface {
    use x_parser::ast::Declaration;

    let mut interface = x_xif::Interface::new(crate_name);
    for declaration in &program.declarations {
        match declaration {
            Declaration::Function(function) => interface.push_function(x_xif::FunctionSig {
                name: function.name.clone(),
                visibility: visibility_of(function.modifiers.visibility),
                type_parameters: function
                    .type_parameters
                    .iter()
                    .map(|parameter| parameter.name.clone())
                    .collect(),
                parameters: function
                    .parameters
                    .iter()
                    .map(|parameter| x_xif::Parameter {
                        name: parameter.name.clone(),
                        ty: parameter.type_annot.as_ref().map(types::type_repr),
                        mode: x_xif::ParamMode::Owned,
                    })
                    .collect(),
                return_type: function.return_type.as_ref().map(types::type_repr),
                effects: function.effects.iter().map(ToString::to_string).collect(),
            }),
            Declaration::ExternFunction(function) => {
                interface.push_function(x_xif::FunctionSig {
                    name: function.name.clone(),
                    visibility: x_xif::Visibility::Public,
                    type_parameters: function
                        .type_parameters
                        .iter()
                        .map(|parameter| parameter.name.clone())
                        .collect(),
                    parameters: function
                        .parameters
                        .iter()
                        .map(|parameter| x_xif::Parameter {
                            name: parameter.name.clone(),
                            ty: parameter.type_annot.as_ref().map(types::type_repr),
                            mode: x_xif::ParamMode::Owned,
                        })
                        .collect(),
                    return_type: function.return_type.as_ref().map(types::type_repr),
                    effects: Vec::new(),
                });
            }
            _ => {}
        }
    }
    interface
}

fn visibility_of(visibility: x_parser::ast::Visibility) -> x_xif::Visibility {
    match visibility {
        x_parser::ast::Visibility::Private => x_xif::Visibility::Private,
        x_parser::ast::Visibility::Public => x_xif::Visibility::Public,
        x_parser::ast::Visibility::Protected => x_xif::Visibility::Protected,
        x_parser::ast::Visibility::Internal => x_xif::Visibility::Internal,
    }
}

/// Freshness of an imported module's `.xif` against its current source.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum InterfaceStatus {
    /// The on-disk interface decodes and matches the module's current source.
    Verified,
    /// The on-disk interface is valid but its signatures differ from the source.
    Stale,
    /// No interface file exists; the source is the only authority.
    Missing,
    /// The interface file exists but cannot be decoded.
    Invalid(String),
    /// The module source itself cannot be resolved or parsed.
    Unresolved(String),
}

/// An imported module's interface together with its freshness.
#[derive(Clone, Debug)]
pub struct ModuleInterface {
    /// Interface recomputed from the module source.
    pub interface: Arc<x_xif::Interface>,
    /// Whether the on-disk interface matches the source.
    pub status: InterfaceStatus,
}

/// Interface status of one `import` in a file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportInterfaceStatus {
    /// Module path exactly as written in the import declaration.
    pub module_path: String,
    /// Freshness of the imported module's interface.
    pub status: InterfaceStatus,
}

/// Reads and verifies an imported module's `.xif` against its source.
#[derive(Debug)]
struct ModuleInterfaceQuery;

impl QueryDef for ModuleInterfaceQuery {
    type Key = ModuleKey;
    type Value = Arc<ModuleInterface>;
    const NAME: &'static str = "module_interface";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let crate_name = match key {
            ModuleKey::Prelude => "prelude".to_string(),
            ModuleKey::Module(module_path) => module_crate_name(module_path),
        };
        let outcome = match cx.query::<ModuleParseQuery>(key.clone()) {
            Ok(outcome) => outcome,
            Err(QueryError::Compute(message)) => {
                return Ok(Arc::new(ModuleInterface {
                    interface: Arc::new(x_xif::Interface::new(crate_name)),
                    status: InterfaceStatus::Unresolved(message),
                }));
            }
            Err(error) => return Err(error),
        };
        let Some(ast) = outcome.program.as_ref() else {
            let detail = outcome
                .failure
                .clone()
                .unwrap_or_else(|| "module did not parse".to_string());
            return Ok(Arc::new(ModuleInterface {
                interface: Arc::new(x_xif::Interface::new(crate_name)),
                status: InterfaceStatus::Unresolved(detail),
            }));
        };
        let computed = interface_from_program(&crate_name, ast);

        let status = match key {
            ModuleKey::Prelude => InterfaceStatus::Missing,
            ModuleKey::Module(module_path) => {
                let loader = cx.query::<ModuleLoaderQuery>(())?;
                match loader
                    .load_interface(module_path)
                    .map_err(QueryError::Compute)?
                {
                    None => InterfaceStatus::Missing,
                    Some(bytes) => match x_xif::Interface::decode(&bytes) {
                        Err(error) => InterfaceStatus::Invalid(error.to_string()),
                        Ok(on_disk) if on_disk == computed => InterfaceStatus::Verified,
                        Ok(_) => InterfaceStatus::Stale,
                    },
                }
            }
        };

        Ok(Arc::new(ModuleInterface {
            interface: Arc::new(computed),
            status,
        }))
    }
}

/// Interface freshness for every `import` in a file.
#[derive(Debug)]
struct ImportInterfacesQuery;

impl QueryDef for ImportInterfacesQuery {
    type Key = FileId;
    type Value = Arc<Vec<ImportInterfaceStatus>>;
    const NAME: &'static str = "import_interfaces";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let outcome = cx.query::<ParseQuery>(*key)?;
        let Some(ast) = outcome.program.as_ref() else {
            return Ok(Arc::new(Vec::new()));
        };
        let mut report = Vec::new();
        for declaration in &ast.declarations {
            let x_parser::ast::Declaration::Import(import) = declaration else {
                continue;
            };
            let interface =
                cx.query::<ModuleInterfaceQuery>(ModuleKey::Module(import.module_path.clone()))?;
            report.push(ImportInterfaceStatus {
                module_path: import.module_path.clone(),
                status: interface.status.clone(),
            });
        }
        Ok(Arc::new(report))
    }
}

fn module_crate_name(module_path: &str) -> String {
    let stripped = module_path
        .trim_start_matches("std.")
        .trim_start_matches("std::")
        .trim_start_matches("std_")
        .trim_start_matches("std");
    stripped
        .rsplit(['.', ':', '/'])
        .next()
        .filter(|segment| !segment.is_empty())
        .unwrap_or(module_path)
        .to_string()
}

/// Result of type checking a file.
///
/// Failure is data (like [`ParseOutcome`]), so checking an erroneous program is
/// cached and the CLI/LSP can render rich diagnostics without re-running the
/// stage.
#[derive(Clone)]
pub struct CheckOutcome {
    /// Type environment, if checking succeeded.
    pub type_env: Option<Arc<TypeEnv>>,
    /// Structured type error, if checking failed.
    pub failure: Option<Arc<x_typechecker::TypeError>>,
}

impl fmt::Debug for CheckOutcome {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("CheckOutcome")
            .field("succeeded", &self.failure.is_none())
            .field("failure", &self.failure)
            .finish_non_exhaustive()
    }
}

fn check_result(outcome: &CheckOutcome) -> Result<Arc<TypeEnv>, QueryError> {
    match (&outcome.type_env, &outcome.failure) {
        (Some(type_env), _) => Ok(type_env.clone()),
        (None, Some(failure)) => Err(QueryError::Compute(failure.to_string())),
        (None, None) => Err(QueryError::Compute(
            "type check produced neither an environment nor a failure".to_string(),
        )),
    }
}

/// Result of type checking a file, including the resulting type environment.
#[derive(Debug)]
pub struct TypeCheckQuery;

impl QueryDef for TypeCheckQuery {
    type Key = FileId;
    type Value = Arc<CheckOutcome>;
    const NAME: &'static str = "typecheck";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let ast = cx.query::<PreparedQuery>(*key)?;
        cx.check_cancelled()?;
        typecheck_with_big_stack(&ast, cx.cancellation_token()).map(Arc::new)
    }
}

/// Runs the type checker on a large stack.
///
/// Deeply nested expressions can overflow the default 1 MiB thread stack; the
/// CLI has always run type checking on a 32 MiB stack, and the driver keeps
/// that behavior so `x check` and the driver agree.
fn typecheck_with_big_stack(
    ast: &Program,
    cancel: CancellationToken,
) -> Result<CheckOutcome, QueryError> {
    std::thread::scope(|scope| {
        let handle = std::thread::Builder::new()
            .name("x-typecheck".to_string())
            .stack_size(32 * 1024 * 1024)
            .spawn_scoped(scope, || {
                x_typechecker::type_check_with_env_cancellable(ast, cancel)
            })
            .map_err(|error| QueryError::Compute(format!("cannot spawn type checker: {error}")))?;

        match handle.join() {
            Ok(Ok(type_env)) => Ok(CheckOutcome {
                type_env: Some(Arc::new(type_env)),
                failure: None,
            }),
            Ok(Err(x_typechecker::TypeError::Cancelled)) => Err(QueryError::Cancelled),
            Ok(Err(failure)) => Ok(CheckOutcome {
                type_env: None,
                failure: Some(Arc::new(failure)),
            }),
            Err(_) => Err(QueryError::Compute("type checker panicked".to_string())),
        }
    })
}

/// MIR lowering options, configurable per session.
#[derive(Debug)]
struct MirOptionsQuery;

impl QueryDef for MirOptionsQuery {
    type Key = ();
    type Value = x_mir::MirLowerOptions;
    const NAME: &'static str = "mir_options";

    fn compute(_cx: &QueryCx<'_>, _key: &Self::Key) -> Result<Self::Value, QueryError> {
        Ok(x_mir::MirLowerOptions::default())
    }
}

/// LIR optimization switches, configurable per session.
#[derive(Debug)]
struct LirOptionsQuery;

impl QueryDef for LirOptionsQuery {
    type Key = ();
    type Value = LirPassOptions;
    const NAME: &'static str = "lir_options";

    fn compute(_cx: &QueryCx<'_>, _key: &Self::Key) -> Result<Self::Value, QueryError> {
        Ok(LirPassOptions::default())
    }
}

/// Backend capability switches for the LIR optimization pipeline.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct LirPassOptions {
    /// Rewrite loop string accumulation to runtime string builders.
    pub string_builder: bool,
    /// Allocate compiler-generated objects from the runtime bump arena.
    pub arena_alloc: bool,
}

/// High-level IR of a file.
#[derive(Debug)]
pub struct HirQuery;

impl QueryDef for HirQuery {
    type Key = FileId;
    type Value = Arc<Hir>;
    const NAME: &'static str = "hir";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let ast = cx.query::<PreparedQuery>(*key)?;
        let outcome = cx.query::<TypeCheckQuery>(*key)?;
        let type_env = outcome.type_env.as_ref().ok_or_else(|| {
            QueryError::Compute(outcome.failure.as_ref().map_or_else(
                || "type check produced neither an environment nor a failure".to_string(),
                |failure| failure.to_string(),
            ))
        })?;
        x_hir::ast_to_hir_with_type_env(&ast, type_env)
            .map(Arc::new)
            .map_err(|error| QueryError::Compute(error.to_string()))
    }
}

/// Mid-level IR of a file, after Perceus analysis responsible lowering.
#[derive(Debug)]
pub struct MirQuery;

impl QueryDef for MirQuery {
    type Key = FileId;
    type Value = Arc<MirModule>;
    const NAME: &'static str = "mir";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let hir = cx.query::<HirQuery>(*key)?;
        let options = cx.query::<MirOptionsQuery>(())?;
        x_mir::lower_hir_to_mir_with_options(&hir, &options)
            .map(Arc::new)
            .map_err(|error| QueryError::Compute(error.to_string()))
    }
}

/// SSA form of a file's MIR. M4's Perceus and closure-conversion work consume
/// this checked representation; [`LirQuery`] de-lowers the Perceus-inserted
/// module back to MIR for code generation.
#[derive(Debug)]
pub struct SsaQuery;

impl QueryDef for SsaQuery {
    type Key = FileId;
    type Value = Arc<x_mir::SsaModule>;
    const NAME: &'static str = "ssa";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let mir = cx.query::<MirQuery>(*key)?;
        let ssa = x_mir::lower_mir_to_ssa(&mir)
            .map_err(|error| QueryError::Compute(error.to_string()))?;
        x_mir::verify_ssa(&ssa).map_err(|errors| {
            QueryError::Compute(
                errors
                    .into_iter()
                    .map(|error| error.to_string())
                    .collect::<Vec<_>>()
                    .join("; "),
            )
        })?;
        Ok(Arc::new(ssa))
    }
}

/// Explicit Perceus ownership facts over a file's SSA, after RC verification.
///
/// This is the analysis half of the SSA Perceus step: dup/drop sites, reuse
/// candidates, and returned values. It does not insert memory operations or
/// affect code generation yet.
#[derive(Debug)]
pub struct OwnershipQuery;

impl QueryDef for OwnershipQuery {
    type Key = FileId;
    type Value = Arc<x_mir::OwnershipReport>;
    const NAME: &'static str = "ownership";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let ssa = cx.query::<SsaQuery>(*key)?;
        x_mir::verify_rc(&ssa).map_err(|errors| {
            QueryError::Compute(
                errors
                    .into_iter()
                    .map(|error| error.to_string())
                    .collect::<Vec<_>>()
                    .join("; "),
            )
        })?;
        Ok(Arc::new(x_mir::analyze_ownership(&ssa)))
    }
}

/// Perceus borrow inference over a file's SSA.
///
/// Classifies reference-counted values as owned, borrowed or copy, and reports
/// consuming sites that need a `dup`. This is the first of the Perceus steps;
/// it does not rewrite the module or affect code generation.
#[derive(Debug)]
pub struct BorrowQuery;

impl QueryDef for BorrowQuery {
    type Key = FileId;
    type Value = Arc<x_mir::BorrowReport>;
    const NAME: &'static str = "borrow";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let ssa = cx.query::<SsaQuery>(*key)?;
        Ok(Arc::new(x_mir::infer_borrows(&ssa)))
    }
}

/// Perceus dup insertion over a file's SSA.
///
/// Rewrites consuming positions that would otherwise move a borrowed value,
/// then re-verifies both SSA dominance and explicit RC placement.
#[derive(Debug)]
pub struct DupInsertionQuery;

impl QueryDef for DupInsertionQuery {
    type Key = FileId;
    type Value = Arc<x_mir::DupInsertion>;
    const NAME: &'static str = "dup_insertion";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let ssa = cx.query::<SsaQuery>(*key)?;
        let insertion = x_mir::insert_dups(&ssa);
        verify_inserted_ssa(&insertion.module)?;
        Ok(Arc::new(insertion))
    }
}

/// Perceus dup + drop insertion over a file's SSA.
///
/// Runs [`x_mir::insert_perceus_ops`], then re-verifies both SSA dominance and
/// explicit RC placement. Owned values that cannot be proven dead on every
/// path are conservatively left without a drop.
#[derive(Debug)]
pub struct PerceusInsertionQuery;

impl QueryDef for PerceusInsertionQuery {
    type Key = FileId;
    type Value = Arc<x_mir::PerceusInsertion>;
    const NAME: &'static str = "perceus_insertion";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let ssa = cx.query::<SsaQuery>(*key)?;
        let insertion = x_mir::insert_perceus_ops(&ssa);
        verify_inserted_ssa(&insertion.module)?;
        Ok(Arc::new(insertion))
    }
}

/// XIR of a file: Perceus-inserted SSA lowered into the dialect framework.
///
/// The query pairs the module with its [`x_xir::Context`], because value and
/// type ids are only meaningful together. It is the input every XIR-consuming
/// backend will receive.
#[derive(Debug)]
pub struct XirQuery;

impl QueryDef for XirQuery {
    type Key = FileId;
    type Value = Arc<x_xir::XirModule>;
    const NAME: &'static str = "xir";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let mir = cx.query::<MirQuery>(*key)?;
        let insertion = cx.query::<PerceusInsertionQuery>(*key)?;
        let mut context = x_xir::Context::new();
        let module = x_xir::lower_mir_module_with_ssa(&mut context, &mir, &insertion.module)
            .map_err(|error| QueryError::Compute(error.to_string()))?;
        x_xir::verify_module(&context, &module).map_err(|errors| {
            QueryError::Compute(
                errors
                    .into_iter()
                    .map(|error| error.to_string())
                    .collect::<Vec<_>>()
                    .join("; "),
            )
        })?;
        Ok(Arc::new(x_xir::XirModule::new(context, module)))
    }
}

fn verify_inserted_ssa(module: &x_mir::SsaModule) -> Result<(), QueryError> {
    x_mir::verify_ssa(module).map_err(|errors| {
        QueryError::Compute(
            errors
                .into_iter()
                .map(|error| error.to_string())
                .collect::<Vec<_>>()
                .join("; "),
        )
    })?;
    x_mir::verify_rc(module).map_err(|errors| {
        QueryError::Compute(
            errors
                .into_iter()
                .map(|error| error.to_string())
                .collect::<Vec<_>>()
                .join("; "),
        )
    })?;
    Ok(())
}

/// Low-level IR of a file, the unified input for every backend.
///
/// Perceus dup/drop/reuse operations are inserted on the SSA form; the module
/// is then de-lowered back to MIR so LIR and the backends execute them. This is
/// the raw lowering result; [`OptimizedLirQuery`] applies the shared
/// optimization passes that backends receive.
#[derive(Debug)]
pub struct LirQuery;

impl QueryDef for LirQuery {
    type Key = FileId;
    type Value = Arc<LirProgram>;
    const NAME: &'static str = "lir";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let mir = cx.query::<MirQuery>(*key)?;
        let insertion = cx.query::<PerceusInsertionQuery>(*key)?;
        let demir = x_mir::lower_ssa_to_mir(&mir, &insertion.module)
            .map_err(|error| QueryError::Compute(error.to_string()))?;
        x_lir::lower_mir_to_lir(&demir)
            .map(Arc::new)
            .map_err(|error| QueryError::Compute(error.to_string()))
    }
}

/// LIR after the shared optimization passes.
///
/// The pass list is fixed and lives here, not in the CLI, so `x compile` and
/// `x build` cannot drift apart. Backend capability switches are inputs, so
/// changing them invalidates only the optimized LIR.
#[derive(Debug)]
pub struct OptimizedLirQuery;

impl QueryDef for OptimizedLirQuery {
    type Key = FileId;
    type Value = Arc<LirProgram>;
    const NAME: &'static str = "optimized_lir";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let mut lir = (*cx.query::<LirQuery>(*key)?).clone();
        let options = cx.query::<LirOptionsQuery>(())?;
        apply_lir_passes(&mut lir, options);
        Ok(Arc::new(lir))
    }
}

/// Shared LIR optimization pipeline, in execution order.
///
/// Every pass is semantics preserving. The order matters and is intentionally
/// centralized: dead local stores before forwarding, forwarding before constant
/// propagation, inline rematerialization before CSE, and loop/guard flag
/// lowering last.
pub fn apply_lir_passes(lir: &mut LirProgram, options: LirPassOptions) {
    if options.string_builder {
        x_lir::optimize_string_builders(lir);
    }
    if options.arena_alloc {
        x_lir::use_arena_alloc(lir);
    }
    x_lir::eliminate_dead_local_stores(lir);
    x_lir::forward_single_use_temporaries(lir);
    x_lir::propagate_constant_globals(lir);
    x_lir::fold_constants(lir);
    x_lir::inline_repeated_locals(lir);
    x_lir::eliminate_common_subexpressions(lir);
    x_lir::sink_pure_into_branch(lir);
    x_lir::simplify_loop_flags(lir);
    x_lir::lower_guard_flags(lir);
}

/// Incremental compilation session.
///
/// A session owns the memo table and the input texts. All stage accessors are
/// cheap on a warm cache: an unedited file validates its memoized chain
/// without recomputing any stage.
pub struct Session {
    db: QueryDb,
}

impl Default for Session {
    fn default() -> Self {
        Self::new()
    }
}

impl fmt::Debug for Session {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("Session").field("db", &self.db).finish()
    }
}

impl Session {
    /// Creates an empty session.
    #[must_use]
    pub fn new() -> Self {
        Self { db: QueryDb::new() }
    }

    /// Returns the underlying query database.
    #[must_use]
    pub fn db(&self) -> &QueryDb {
        &self.db
    }

    /// Returns the current revision.
    #[must_use]
    pub fn revision(&self) -> Revision {
        self.db.revision()
    }

    /// Returns a snapshot of the query statistics.
    #[must_use]
    pub fn stats(&self) -> QueryStats {
        self.db.stats()
    }

    /// Requests cancellation.
    ///
    /// The current stage (parse, type check, lowering) runs to completion; the
    /// next query boundary returns [`QueryError::Cancelled`]. Long-running
    /// callers loop over queries and observe the flag between files.
    pub fn cancel(&self) {
        self.db.cancel();
    }

    /// Clears a previous cancellation request.
    pub fn clear_cancel(&self) {
        self.db.clear_cancel();
    }

    /// Sets (or replaces) the source text of `file` and advances the revision.
    pub fn set_source(&self, file: FileId, text: impl Into<Arc<str>>) -> Revision {
        self.db.set_input::<SourceText>(file, text.into())
    }

    /// Sets the crate name written into `.xif` interfaces and advances the
    /// revision (interfaces are query results and must be recomputed).
    pub fn set_crate_name(&self, name: impl Into<Arc<str>>) -> Revision {
        self.db.set_input::<CrateNameQuery>((), name.into())
    }

    /// Sets (or replaces) the module loader used for import expansion and
    /// standard prelude injection, and advances the revision.
    ///
    /// Call this once before the first query. Replacing the loader invalidates
    /// every prepared program, which is what a file-watcher or package update
    /// needs.
    pub fn set_module_loader(&self, loader: Arc<dyn ModuleLoader>) -> Revision {
        self.db.set_input::<ModuleLoaderQuery>((), loader)
    }

    /// Overrides the source text of `module_path` for this session.
    ///
    /// A file watcher calls this when an imported module changes on disk; only
    /// files that import the module are invalidated.
    pub fn set_module_source(&self, module_path: &str, text: impl Into<Arc<str>>) -> Revision {
        self.db
            .set_input::<ModuleTextQuery>(ModuleKey::Module(module_path.to_string()), text.into())
    }

    /// Overrides the standard prelude text for this session.
    pub fn set_prelude(&self, text: impl Into<Arc<str>>) -> Revision {
        self.db
            .set_input::<ModuleTextQuery>(ModuleKey::Prelude, text.into())
    }

    /// Sets (or replaces) the MIR lowering options and advances the revision.
    pub fn set_mir_options(&self, options: x_mir::MirLowerOptions) -> Revision {
        self.db.set_input::<MirOptionsQuery>((), options)
    }

    /// Sets (or replaces) the LIR pass options and advances the revision.
    pub fn set_lir_options(&self, options: LirPassOptions) -> Revision {
        self.db.set_input::<LirOptionsQuery>((), options)
    }

    /// Returns the source text previously set for `file`.
    pub fn source_text(&self, file: FileId) -> Result<Arc<str>, QueryError> {
        self.db.query::<SourceText>(file)
    }

    /// Returns the lossless syntax tree for `file`.
    ///
    /// The tree preserves comments and whitespace and round-trips byte for
    /// byte; `--emit cst` and the language server read it through this query.
    pub fn syntax_tree(&self, file: FileId) -> Result<Arc<x_syntax::SyntaxTree>, QueryError> {
        self.db.query::<SyntaxTreeQuery>(file)
    }

    /// Returns the grammar-level structure for `file`.
    ///
    /// The structure classifies top-level items, parameter lists, blocks,
    /// statements, and expressions over the same lossless tokens. It never
    /// fails: malformed input yields coarser nodes.
    pub fn syntax_structure(
        &self,
        file: FileId,
    ) -> Result<Arc<x_syntax::SyntaxStructure>, QueryError> {
        self.db.query::<SyntaxStructureQuery>(file)
    }

    /// Returns the query-cached symbol index for `file`.
    ///
    /// The index is built from the lossless tree, so definition and reference
    /// requests keep working while the file has parse errors.
    pub fn symbols(&self, file: FileId) -> Result<Arc<SymbolIndex>, QueryError> {
        self.db.query::<symbols::SymbolIndexQuery>(file)
    }

    /// Parses `file` without expanding imports or injecting the prelude.
    pub fn parse(&self, file: FileId) -> Result<Arc<Program>, QueryError> {
        let outcome = self.db.query::<ParseQuery>(file)?;
        outcome
            .program
            .clone()
            .ok_or_else(|| parse_failure_error(&outcome))
    }

    /// Returns the structured parse outcome, including failures.
    ///
    /// Use this for diagnostics; [`Session::parse`] collapses failure to a
    /// query error.
    pub fn parse_outcome(&self, file: FileId) -> Result<Arc<ParseOutcome>, QueryError> {
        self.db.query::<ParseQuery>(file)
    }

    /// Returns the program after import expansion and prelude injection.
    pub fn prepare(&self, file: FileId) -> Result<Arc<Program>, QueryError> {
        self.db.query::<PreparedQuery>(file)
    }

    /// Type checks `file` and returns the resulting type environment.
    pub fn typecheck(&self, file: FileId) -> Result<Arc<TypeEnv>, QueryError> {
        let outcome = self.db.query::<TypeCheckQuery>(file)?;
        check_result(&outcome)
    }

    /// Type checks many files on a bounded worker pool, preserving input order.
    ///
    /// Files must share one module-resolution context (the session's loader).
    pub fn check_batch(
        &self,
        files: &[FileId],
        workers: usize,
    ) -> Vec<Result<Arc<TypeEnv>, QueryError>> {
        self.db
            .query_batch::<TypeCheckQuery>(files, workers)
            .into_iter()
            .map(|result| result.and_then(|outcome| check_result(&outcome)))
            .collect()
    }

    /// Returns the structured type-check outcome, including failures.
    ///
    /// Use this for diagnostics; [`Session::typecheck`] collapses failure to a
    /// query error.
    pub fn check_outcome(&self, file: FileId) -> Result<Arc<CheckOutcome>, QueryError> {
        self.db.query::<TypeCheckQuery>(file)
    }

    /// Runs the check pipeline (parse + type check) for `file`.
    ///
    /// This is the driver entry point behind `x check`; the CLI should call
    /// this instead of composing the stages itself.
    pub fn check(&self, file: FileId) -> Result<Arc<TypeEnv>, QueryError> {
        self.typecheck(file)
    }

    /// Returns the M2 `.xif` interface skeleton for `file`.
    pub fn interface(&self, file: FileId) -> Result<Arc<x_xif::Interface>, QueryError> {
        self.db.query::<InterfaceQuery>(file)
    }

    /// Reads the `.xif` for `module_path` and verifies it against the module's
    /// current source.
    ///
    /// The source is still resolved through the session's module loader, so
    /// the interface and the type checker agree on which file a module path
    /// denotes. The returned interface is always the one recomputed from
    /// source; [`ModuleInterface::status`] reports whether the file on disk is
    /// fresh.
    pub fn module_interface(&self, module_path: &str) -> Result<Arc<ModuleInterface>, QueryError> {
        self.db
            .query::<ModuleInterfaceQuery>(ModuleKey::Module(module_path.to_string()))
    }

    /// Returns interface freshness for every `import` in `file`.
    pub fn import_interfaces(
        &self,
        file: FileId,
    ) -> Result<Arc<Vec<ImportInterfaceStatus>>, QueryError> {
        self.db.query::<ImportInterfacesQuery>(file)
    }

    /// Returns the automatically injected prelude's interface.
    ///
    /// Tools use this to offer completion/hover for prelude functions without
    /// treating the prelude as a file in the workspace.
    pub fn prelude_interface(&self) -> Result<Arc<ModuleInterface>, QueryError> {
        self.db.query::<ModuleInterfaceQuery>(ModuleKey::Prelude)
    }

    /// Lowers `file` to HIR.
    pub fn hir(&self, file: FileId) -> Result<Arc<Hir>, QueryError> {
        self.db.query::<HirQuery>(file)
    }

    /// Lowers `file` to MIR.
    pub fn mir(&self, file: FileId) -> Result<Arc<MirModule>, QueryError> {
        self.db.query::<MirQuery>(file)
    }

    /// Lowers `file` to SSA MIR and verifies the result.
    pub fn ssa(&self, file: FileId) -> Result<Arc<x_mir::SsaModule>, QueryError> {
        self.db.query::<SsaQuery>(file)
    }

    /// Runs SSA Perceus ownership analysis and RC verification.
    pub fn ownership(&self, file: FileId) -> Result<Arc<x_mir::OwnershipReport>, QueryError> {
        self.db.query::<OwnershipQuery>(file)
    }

    /// Infers Perceus ownership classes and dup requirements for `file`.
    pub fn borrows(&self, file: FileId) -> Result<Arc<x_mir::BorrowReport>, QueryError> {
        self.db.query::<BorrowQuery>(file)
    }

    /// Inserts required `Dup` operations and re-verifies the SSA.
    pub fn insert_dups(&self, file: FileId) -> Result<Arc<x_mir::DupInsertion>, QueryError> {
        self.db.query::<DupInsertionQuery>(file)
    }

    /// Inserts both `Dup` and `Drop` operations and re-verifies the SSA.
    pub fn insert_perceus_ops(
        &self,
        file: FileId,
    ) -> Result<Arc<x_mir::PerceusInsertion>, QueryError> {
        self.db.query::<PerceusInsertionQuery>(file)
    }

    /// Lowers `file` to XIR and verifies the module.
    ///
    /// The result keeps its [`x_xir::Context`] alongside the module; pass both
    /// to XIR backends or the printer.
    pub fn xir(&self, file: FileId) -> Result<Arc<x_xir::XirModule>, QueryError> {
        self.db.query::<XirQuery>(file)
    }

    /// Lowers `file` to LIR without the shared optimization passes.
    pub fn lir(&self, file: FileId) -> Result<Arc<LirProgram>, QueryError> {
        self.db.query::<LirQuery>(file)
    }

    /// Lowers `file` to LIR and applies the shared optimization passes.
    pub fn optimized_lir(&self, file: FileId) -> Result<Arc<LirProgram>, QueryError> {
        self.db.query::<OptimizedLirQuery>(file)
    }

    /// Runs the compile pipeline through optimized LIR for `file`.
    ///
    /// Backends consume the returned LIR; this is the driver entry point they
    /// should call instead of composing the stages themselves.
    pub fn compile(&self, file: FileId) -> Result<Arc<LirProgram>, QueryError> {
        self.optimized_lir(file)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashMap;

    const PROGRAM: &str = "let a = 3\nlet b = 5\nlet c = a + b\nc\n";

    #[derive(Debug)]
    struct TestLoader {
        modules: HashMap<String, String>,
        prelude: String,
    }

    impl ModuleLoader for TestLoader {
        fn load_module(&self, module_path: &str) -> Result<Option<Arc<str>>, String> {
            Ok(self
                .modules
                .get(module_path)
                .map(|text| Arc::from(text.as_str())))
        }

        fn load_prelude(&self) -> Result<Arc<str>, String> {
            Ok(Arc::from(self.prelude.as_str()))
        }
    }

    fn test_loader() -> Arc<dyn ModuleLoader> {
        let mut modules = HashMap::new();
        modules.insert(
            "std.math".to_string(),
            "function double(x: integer) -> integer { x * 2 }\n\
             function triple(x: integer) -> integer { x * 3 }\n"
                .to_string(),
        );
        Arc::new(TestLoader {
            modules,
            prelude: "function prelude_helper() -> integer { 7 }\n".to_string(),
        })
    }

    fn function_names(program: &Program) -> Vec<&str> {
        program
            .declarations
            .iter()
            .filter_map(|declaration| match declaration {
                x_parser::ast::Declaration::Function(function) => Some(function.name.as_str()),
                _ => None,
            })
            .collect()
    }

    fn session_with(text: &str) -> (Session, FileId) {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_source(file, text);
        (session, file)
    }

    #[test]
    fn source_roundtrip() {
        let (session, file) = session_with("let x = 1\nx\n");
        assert_eq!(
            session.source_text(file).unwrap().as_ref(),
            "let x = 1\nx\n"
        );
        assert!(session.source_text(FileId::new(9)).is_err());
    }

    #[test]
    fn syntax_tree_is_lossless_and_cached() {
        let source = "let x = 1 // note\nlet y = 2\n";
        let (session, file) = session_with(source);

        let tree = session.syntax_tree(file).unwrap();
        assert_eq!(tree.to_source(), source);

        let before = session.stats();
        session.syntax_tree(file).unwrap();
        assert_eq!(session.stats().recomputed, before.recomputed);
    }

    #[test]
    fn syntax_structure_exposes_statements_and_is_cached() {
        let source = "function add(a: integer, b: integer) -> integer {\n    a + b\n}\n";
        let (session, file) = session_with(source);

        let structure = session.syntax_structure(file).unwrap();
        assert_eq!(structure.roots().len(), 1);
        let mut kinds = Vec::new();
        structure.walk(&mut |node| kinds.push(node.kind()));
        assert!(kinds.contains(&x_syntax::NodeKind::Function));
        assert!(kinds.contains(&x_syntax::NodeKind::Block));
        assert!(kinds.contains(&x_syntax::NodeKind::BinaryExpression));

        let before = session.stats();
        session.syntax_structure(file).unwrap();
        assert_eq!(session.stats().recomputed, before.recomputed);
    }

    #[test]
    fn full_pipeline_reaches_lir() {
        let (session, file) = session_with(PROGRAM);

        assert!(session.parse(file).is_ok());
        assert!(session.typecheck(file).is_ok());

        let hir = session.hir(file).unwrap();
        assert!(!hir.declarations.is_empty() || !hir.statements.is_empty());

        let mir = session.mir(file).unwrap();
        assert!(!mir.functions.is_empty());

        let lir = session.lir(file).unwrap();
        assert!(!lir.declarations.is_empty());
    }

    #[test]
    fn second_pipeline_run_is_cached() {
        let (session, file) = session_with(PROGRAM);
        session.lir(file).unwrap();

        let before = session.stats();
        session.lir(file).unwrap();
        let after = session.stats();

        assert_eq!(after.recomputed, before.recomputed);
        assert!(after.hits > before.hits);
    }

    #[test]
    fn interface_captures_own_signatures_only() {
        let source = "export function add(a: integer, b: integer) -> integer { a + b }\n\
                      function helper(x: integer) -> integer with IO { x }\n";
        let (session, file) = session_with(source);
        session.set_module_loader(test_loader());
        session.set_crate_name("demo");

        let interface = session.interface(file).unwrap();
        assert_eq!(interface.crate_name, "demo");
        assert_eq!(interface.functions.len(), 2);
        assert!(
            interface
                .functions
                .iter()
                .all(|function| !function.name.contains("prelude")),
            "prelude declarations must not leak into the interface"
        );

        let add = interface
            .functions
            .iter()
            .find(|function| function.name == "add")
            .expect("add signature");
        assert_eq!(add.return_type, Some(x_xif::TypeRepr::Int));
        assert_eq!(add.parameters.len(), 2);
        assert_eq!(add.parameters[0].ty, Some(x_xif::TypeRepr::Int));

        let helper = interface
            .functions
            .iter()
            .find(|function| function.name == "helper")
            .expect("helper signature");
        assert_eq!(helper.effects, vec!["IO".to_string()]);

        let encoded = interface.encode().expect("encode interface");
        assert_eq!(
            &x_xif::Interface::decode(&encoded).expect("decode interface"),
            interface.as_ref()
        );
    }

    #[test]
    fn interface_is_recomputed_after_crate_name_change() {
        let (session, file) = session_with("function f() -> integer { 1 }\n");
        let first = session.interface(file).unwrap();
        assert_eq!(first.crate_name, "main");

        session.set_crate_name("renamed");
        let second = session.interface(file).unwrap();
        assert_eq!(second.crate_name, "renamed");
    }

    #[test]
    fn editing_one_file_does_not_recompute_untouched_files() {
        let session = Session::new();
        let edited = FileId::new(0);
        let untouched = FileId::new(1);
        session.set_source(edited, PROGRAM);
        session.set_source(untouched, PROGRAM);

        session.lir(edited).unwrap();
        session.lir(untouched).unwrap();

        session.set_source(edited, "let a = 1\nlet b = 2\nlet c = a + b\nc\n");
        session.lir(edited).unwrap();

        let before = session.stats();
        session.lir(untouched).unwrap();
        let after = session.stats();

        assert_eq!(after.recomputed, before.recomputed);
        assert!(after.hits > before.hits);
    }

    #[test]
    fn cancellation_stops_queries() {
        let (session, file) = session_with(PROGRAM);
        session.cancel();
        assert_eq!(session.parse(file), Err(QueryError::Cancelled));
        session.clear_cancel();
        assert!(session.parse(file).is_ok());
    }

    #[test]
    fn cancelled_typecheck_is_not_cached_as_a_type_error() {
        let (session, file) = session_with(PROGRAM);
        session.parse(file).unwrap();
        session.cancel();
        assert!(matches!(
            session.typecheck(file),
            Err(QueryError::Cancelled)
        ));
        session.clear_cancel();
        assert!(session.typecheck(file).is_ok());
    }

    #[test]
    fn session_is_send_and_sync() {
        fn assert_send_sync<T: Send + Sync>() {}
        assert_send_sync::<Session>();
    }

    #[test]
    fn parallel_queries_match_serial_results() {
        let serial_session = Session::new();
        let parallel_session = Session::new();
        let programs: Vec<String> = (0..8u32)
            .map(|index| {
                format!(
                    "let a = {}\nlet b = {}\nlet c = a + b\nc\n",
                    index,
                    index + 1
                )
            })
            .collect();

        for (index, program) in (0..8u32).zip(&programs) {
            let file = FileId::new(index);
            serial_session.set_source(file, program.as_str());
            parallel_session.set_source(file, program.as_str());
        }

        let serial: Vec<_> = (0..8u32)
            .map(|index| serial_session.lir(FileId::new(index)).unwrap())
            .collect();

        let parallel: Vec<_> = std::thread::scope(|scope| {
            let session = &parallel_session;
            let handles: Vec<_> = (0..8u32)
                .map(|index| scope.spawn(move || session.lir(FileId::new(index)).unwrap()))
                .collect();
            handles
                .into_iter()
                .map(|handle| handle.join().unwrap())
                .collect()
        });

        for (index, lir) in parallel.iter().enumerate() {
            assert_eq!(lir, &serial[index], "file {index} diverged in parallel");
        }
    }

    #[test]
    fn without_loader_prepare_is_identity() {
        let (session, file) = session_with(PROGRAM);
        assert_eq!(session.prepare(file), session.parse(file));
    }

    #[test]
    fn loader_expands_imports_and_injects_prelude() {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_module_loader(test_loader());
        session.set_source(
            file,
            "import std.math\nfunction main() -> integer { double(21) + prelude_helper() }\n",
        );

        let prepared = session.prepare(file).unwrap();
        let names = function_names(&prepared);
        assert!(names.contains(&"main"));
        assert!(names.contains(&"double"));
        assert!(names.contains(&"triple"));
        assert!(names.contains(&"prelude_helper"));
        assert!(
            !prepared
                .declarations
                .iter()
                .any(|declaration| matches!(declaration, x_parser::ast::Declaration::Import(_))),
            "imports must be expanded away before type checking"
        );

        assert!(session.check(file).is_ok());
        assert!(session.lir(file).is_ok());
    }

    #[test]
    fn specific_import_inserts_only_named_symbol() {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_module_loader(test_loader());
        session.set_source(
            file,
            "import std.math.{double}\nfunction main() -> integer { double(21) }\n",
        );

        let prepared = session.prepare(file).unwrap();
        let names = function_names(&prepared);
        assert!(names.contains(&"double"));
        assert!(!names.contains(&"triple"));
        assert!(session.check(file).is_ok());
    }

    #[test]
    fn user_definitions_override_prelude() {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_module_loader(test_loader());
        session.set_source(
            file,
            "function prelude_helper() -> integer { 1 }\nprelude_helper()\n",
        );

        let prepared = session.prepare(file).unwrap();
        assert_eq!(
            function_names(&prepared)
                .iter()
                .filter(|name| **name == "prelude_helper")
                .count(),
            1,
            "the prelude must not duplicate a user-defined callable"
        );
        assert!(session.check(file).is_ok());
    }

    #[test]
    fn preparation_is_cached_and_loader_replacement_invalidates() {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_module_loader(test_loader());
        session.set_source(
            file,
            "import std.math\nfunction main() -> integer { double(21) }\n",
        );

        session.prepare(file).unwrap();
        let before = session.stats();
        session.prepare(file).unwrap();
        let after = session.stats();
        assert_eq!(after.recomputed, before.recomputed);
        assert!(after.hits > before.hits);

        session.set_module_loader(test_loader());
        session.prepare(file).unwrap();
        assert!(
            session.stats().recomputed > after.recomputed,
            "a new loader must invalidate prepared programs"
        );
    }

    #[test]
    fn module_text_override_invalidates_only_importers() {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_module_loader(test_loader());
        session.set_source(
            file,
            "import std.math\nfunction main() -> integer { double(21) }\n",
        );

        let before = session.prepare(file).unwrap();
        assert!(function_names(&before).contains(&"double"));

        session.set_module_source(
            "std.math",
            "function half(x: integer) -> integer { x / 2 }\n",
        );
        let after = session.prepare(file).unwrap();
        assert!(function_names(&after).contains(&"half"));
        assert!(!function_names(&after).contains(&"double"));

        // An unrelated module edit must leave this file's chain backdated.
        let stats_before = session.stats();
        session.set_module_source("std.other", "function other() -> integer { 1 }\n");
        session.prepare(file).unwrap();
        assert_eq!(
            session.stats().recomputed,
            stats_before.recomputed,
            "unrelated module edits must not recompute prepared programs"
        );
    }

    #[test]
    fn prelude_text_override_is_used() {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_module_loader(test_loader());
        session.set_prelude("function custom_helper() -> integer { 5 }\n");
        session.set_source(file, "function main() -> integer { custom_helper() }\n");

        let prepared = session.prepare(file).unwrap();
        assert!(function_names(&prepared).contains(&"custom_helper"));
        assert!(!function_names(&prepared).contains(&"prelude_helper"));
        assert!(session.check(file).is_ok());
    }

    #[test]
    fn check_batch_preserves_order_and_reports_failures() {
        let session = Session::new();
        let files: Vec<FileId> = (0..6u32).map(FileId::new).collect();

        for (index, file) in files.iter().enumerate() {
            let program = if index == 3 {
                "let x: integer = \"text\"\n"
            } else {
                "let x = 1\nx\n"
            };
            session.set_source(*file, program);
        }

        let results = session.check_batch(&files, 3);
        assert_eq!(results.len(), files.len());
        for (index, result) in results.iter().enumerate() {
            assert_eq!(result.is_ok(), index != 3, "file {index}");
        }
    }

    #[test]
    fn parse_failure_is_structured() {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_source(file, "let x =\n");

        let outcome = session.parse_outcome(file).unwrap();
        assert!(outcome.program.is_none());
        let failure = outcome.failure.as_ref().expect("parse failure");
        assert!(!failure.message.is_empty());
        assert!(failure.span.is_some(), "parse failure should carry a span");
        assert!(session.parse(file).is_err());
    }

    #[test]
    fn type_failure_is_structured() {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_source(file, "let x: integer = \"text\"\n");

        let outcome = session.check_outcome(file).unwrap();
        assert!(outcome.type_env.is_none());
        assert!(outcome.failure.is_some(), "expected a type error");
        assert!(session.check(file).is_err());
    }
}

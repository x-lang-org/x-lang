//! End-to-end driver tests against the repository's real standard library.
//!
//! The unit tests use a fake loader; these tests prove that the driver's
//! preparation step accepts the actual `prelude.x`/`std.types` sources that
//! `x run` and `x check` use, and that the shared [`DiskModuleLoader`] applies
//! the same resolution and de-duplication rules the CLI used to implement
//! itself.

use std::path::PathBuf;
use std::sync::Arc;

use x_base::FileId;
use x_driver::{DiskModuleLoader, Session};
use x_parser::ast::Declaration;

fn stdlib_dir() -> PathBuf {
    let stdlib = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../library/stdlib");
    assert!(
        stdlib.join("prelude.x").exists(),
        "repository stdlib must exist at {}",
        stdlib.display()
    );
    stdlib
}

fn session_with(source: &str, project_dir: PathBuf) -> (Session, FileId) {
    let session = Session::new();
    let file = FileId::new(0);
    session.set_source(file, source);
    session.set_module_loader(Arc::new(DiskModuleLoader::new(stdlib_dir(), project_dir)));
    (session, file)
}

fn extern_function_count(program: &x_parser::ast::Program, name: &str) -> usize {
    program
        .declarations
        .iter()
        .filter(|declaration| {
            matches!(
                declaration,
                Declaration::ExternFunction(function) if function.name == name
            )
        })
        .count()
}

#[test]
fn real_stdlib_prelude_and_imports_reach_lir() {
    let (session, file) = session_with("import std.types\n\nprintln(\"hello\")\n", stdlib_dir());

    let prepared = session.prepare(file).expect("preparation must succeed");
    assert!(
        prepared
            .declarations
            .iter()
            .any(|declaration| matches!(declaration, Declaration::Function(function) if function.name == "println")),
        "prelude's println must be inlined"
    );
    assert!(
        !prepared
            .declarations
            .iter()
            .any(|declaration| matches!(declaration, Declaration::Import(_))),
        "imports must be expanded away"
    );

    session.check(file).expect("type checking must succeed");
    let lir = session.compile(file).expect("LIR lowering must succeed");
    assert!(!lir.declarations.is_empty());
}

#[test]
fn nested_project_imports_resolve_recursively() {
    let project_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/integration/modules/nested_imports");
    let source = std::fs::read_to_string(project_dir.join("main.x"))
        .expect("nested import fixture must be readable");

    let (session, file) = session_with(&source, project_dir);
    let prepared = session.prepare(file).expect("nested imports must resolve");

    assert!(prepared.declarations.iter().any(|declaration| matches!(
        declaration,
        Declaration::Variable(var) if var.simple_name() == Some("base_value")
    )));
    assert!(prepared.declarations.iter().any(
        |declaration| matches!(declaration, Declaration::Function(function) if function.name == "add_base")
    ));
    assert!(
        !prepared.declarations.iter().any(|declaration| matches!(
            declaration,
            Declaration::Import(import) if import.module_path == "middle" || import.module_path == "base"
        )),
        "nested project imports should be expanded before type checking"
    );

    session
        .check(file)
        .expect("prepared program must type check");
}

#[test]
fn explicit_prelude_import_is_not_injected_twice() {
    let (session, file) = session_with("import std.prelude\nprintln(\"hello\")\n", stdlib_dir());

    let prepared = session.prepare(file).expect("prelude import must resolve");
    assert_eq!(
        extern_function_count(&prepared, "puts"),
        1,
        "prelude externs should only be injected once"
    );
    session
        .check(file)
        .expect("prepared program must type check");
}

#[test]
fn transitive_std_imports_do_not_duplicate_prelude_externs() {
    let stdlib = stdlib_dir();
    let source =
        std::fs::read_to_string(stdlib.join("panic.x")).expect("std panic module must be readable");

    let (session, file) = session_with(&source, stdlib);

    let prepared = session.prepare(file).expect("std module must prepare");
    assert_eq!(
        extern_function_count(&prepared, "puts"),
        1,
        "transitive std imports should not duplicate prelude externs"
    );
}

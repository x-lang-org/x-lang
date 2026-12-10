//! Program preparation: module import expansion and standard prelude injection.
//!
//! The CLI originally performed this work by reading files directly. The driver
//! keeps the same inlining semantics but obtains module text through a
//! [`ModuleLoader`], so the preparation step can live inside a query and be
//! invalidated when the loader (or the source text) changes.
//!
//! Import handling is intentionally the existing single-AST inlining model:
//! imported declarations are inserted at the import site, duplicate identities
//! are suppressed, and top-level statements of imported modules are ignored.
//! A real module graph with per-module type checking arrives in M3.

use std::collections::HashSet;

use x_parser::ast::Program;

/// Reads module and prelude sources for program preparation.
///
/// Implementations perform the filesystem (or virtual filesystem) work; the
/// driver only decides *which* modules to load. A loader must be `Send + Sync`
/// because query values are shared across threads.
pub trait ModuleLoader: Send + Sync + 'static {
    /// Returns whether preparation is enabled.
    ///
    /// The default loader used by a fresh [`crate::Session`] returns `false`;
    /// such sessions compile the raw file without imports or prelude, which is
    /// what unit tests and small snippets want.
    fn is_enabled(&self) -> bool {
        true
    }

    /// Loads `module_path`, or returns `None` if it cannot be resolved.
    fn load_module(&self, module_path: &str) -> Result<Option<std::sync::Arc<str>>, String>;

    /// Loads the automatically injected standard prelude.
    fn load_prelude(&self) -> Result<std::sync::Arc<str>, String>;

    /// Loads the compiled `.xif` interface for `module_path`, if one exists.
    ///
    /// The driver uses this to verify that an imported module's on-disk
    /// interface still matches its source. Loaders without interface files
    /// return `None`; the default keeps existing loaders source-only.
    fn load_interface(&self, _module_path: &str) -> Result<Option<Vec<u8>>, String> {
        Ok(None)
    }
}

/// Provides parsed module programs during preparation.
///
/// The driver implements this on top of its module queries, so each module is
/// parsed once per session and can be invalidated independently.
pub(crate) trait ModuleProvider {
    fn module(&self, module_path: &str) -> Result<Program, String>;
    fn prelude(&self) -> Result<Program, String>;
}

/// Expands imports and injects the prelude into `program`.
pub(crate) fn prepare_program(
    mut program: Program,
    loader: &dyn ModuleProvider,
) -> Result<Program, String> {
    resolve_imports(&mut program, loader)?;
    inject_prelude(&mut program, loader)?;
    // The prelude may itself contain imports (it does: `import std.types`).
    resolve_imports(&mut program, loader)?;
    Ok(program)
}

fn resolve_imports(program: &mut Program, loader: &dyn ModuleProvider) -> Result<(), String> {
    loop {
        let imports_to_process: Vec<(usize, x_parser::ast::ImportDecl)> = program
            .declarations
            .iter()
            .enumerate()
            .filter_map(|(index, declaration)| match declaration {
                x_parser::ast::Declaration::Import(import) => Some((index, import.clone())),
                _ => None,
            })
            .collect();

        if imports_to_process.is_empty() {
            break;
        }

        let processed: Vec<x_parser::ast::ImportDecl> = imports_to_process
            .iter()
            .map(|(_, import)| import.clone())
            .collect();

        for (original_index, import) in imports_to_process {
            let module_program = loader.module(&import.module_path)?;

            match &import.symbols[..] {
                // `import std.Option` — insert every declaration.
                [] => insert_module_declarations(program, original_index, module_program),
                symbols => {
                    for symbol in symbols {
                        match symbol {
                            x_parser::ast::ImportSymbol::All => insert_module_declarations(
                                program,
                                original_index,
                                module_program.clone(),
                            ),
                            x_parser::ast::ImportSymbol::Named(name, alias) => {
                                insert_specific_symbol(
                                    program,
                                    original_index,
                                    &module_program,
                                    name,
                                    alias.as_deref(),
                                );
                            }
                        }
                    }
                }
            }
        }

        // Drop this round's import declarations; imports introduced by the
        // inserted modules are handled by the next iteration.
        program
            .declarations
            .retain(|declaration| match declaration {
                x_parser::ast::Declaration::Import(import) => {
                    !processed.iter().any(|candidate| candidate == import)
                }
                _ => true,
            });
    }

    Ok(())
}

fn inject_prelude(program: &mut Program, loader: &dyn ModuleProvider) -> Result<(), String> {
    let prelude = loader.prelude()?;

    let existing: HashSet<_> = program
        .declarations
        .iter()
        .filter_map(declaration_identity_key)
        .collect();

    let mut declarations: Vec<_> = prelude
        .declarations
        .into_iter()
        .filter(|declaration| match declaration_identity_key(declaration) {
            Some(key) => !existing.contains(&key),
            None => true,
        })
        .collect();

    declarations.extend(program.declarations.clone());
    program.declarations = declarations;
    Ok(())
}

fn declaration_identity_key(
    declaration: &x_parser::ast::Declaration,
) -> Option<(&'static str, String)> {
    use x_parser::ast::Declaration;

    match declaration {
        Declaration::Variable(variable) => variable
            .simple_name()
            .map(|name| ("variable", name.to_string())),
        // Functions and external functions share one call namespace: a user
        // `pow` must replace the prelude's `external "c" function pow`.
        Declaration::Function(function) => Some(("callable", function.name.clone())),
        Declaration::ExternFunction(function) => Some(("callable", function.name.clone())),
        Declaration::Class(class) => Some(("class", class.name.clone())),
        Declaration::Trait(trait_decl) => Some(("trait", trait_decl.name.clone())),
        Declaration::Enum(enum_decl) => Some(("enum", enum_decl.name.clone())),
        Declaration::Record(record) => Some(("record", record.name.clone())),
        Declaration::Effect(effect) => Some(("effect", effect.name.clone())),
        Declaration::TypeAlias(alias) => Some(("type_alias", alias.name.clone())),
        Declaration::Newtype(newtype) => Some(("newtype", newtype.name.clone())),
        Declaration::Module(module) => Some(("module", module.name.clone())),
        Declaration::Import(import) => Some(("import", import.module_path.clone())),
        Declaration::Export(export) => Some(("export", export.symbol.clone())),
        Declaration::Implement(_) => None,
    }
}

fn should_insert_declaration(program: &Program, declaration: &x_parser::ast::Declaration) -> bool {
    if matches!(declaration, x_parser::ast::Declaration::Import(_)) {
        return true;
    }

    match declaration_identity_key(declaration) {
        Some(key) => !program
            .declarations
            .iter()
            .filter_map(declaration_identity_key)
            .any(|existing| existing == key),
        None => true,
    }
}

fn insert_module_declarations(program: &mut Program, import_index: usize, module_program: Program) {
    for declaration in module_program.declarations.into_iter().rev() {
        if should_insert_declaration(program, &declaration) {
            program.declarations.insert(import_index, declaration);
        }
    }
}

fn insert_specific_symbol(
    program: &mut Program,
    import_index: usize,
    module_program: &Program,
    name: &str,
    _alias: Option<&str>,
) {
    for declaration in &module_program.declarations {
        let matches = match declaration {
            x_parser::ast::Declaration::TypeAlias(alias) => alias.name == name,
            x_parser::ast::Declaration::Enum(enum_decl) => enum_decl.name == name,
            x_parser::ast::Declaration::Function(function) => function.name == name,
            x_parser::ast::Declaration::Class(class) => class.name == name,
            _ => false,
        };

        if matches {
            if should_insert_declaration(program, declaration) {
                program
                    .declarations
                    .insert(import_index, declaration.clone());
            }
            break;
        }
    }
}

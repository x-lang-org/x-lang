//! Lightweight symbol index used by the language server.
//!
//! The index is query-cached and derived from the lossless syntax tree, so it
//! keeps working while the file has parse errors (the common state during an
//! edit). Definition tokens are recognised by the keyword that introduces
//! them; references are identifier tokens whose name resolves to exactly one
//! definition. This is deliberately name-based: real scope resolution belongs
//! to `x-semantic`, and the driver query contract will not change when it
//! arrives.

use std::collections::HashMap;
use std::sync::Arc;

use x_base::{FileId, Span};
use x_parser::ast::{Program, StatementKind};
use x_query::{QueryCx, QueryDef, QueryError};
use x_syntax::{LexSpan, SyntaxToken, SyntaxTree, Token};

use crate::SyntaxTreeQuery;

/// Broad symbol category used by LSP and tooling.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SymbolKind {
    /// Function or method declaration.
    Function,
    /// `let` / `const` / `var` binding.
    Variable,
    /// Class, struct, enum, trait, interface, record, newtype, alias, effect.
    Type,
    /// Module declaration.
    Module,
    /// Anything else recognised as a name.
    Other,
}

/// A definition site.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SymbolDefinition {
    /// Declared name.
    pub name: String,
    /// Symbol category.
    pub kind: SymbolKind,
    /// Span of the name token itself (not the whole declaration).
    pub span: Span,
    /// Rendered declaration for hover (`function add(a: Int) -> Int`).
    ///
    /// Present when the file parsed; `None` while the file is mid-edit and the
    /// AST is unavailable.
    pub detail: Option<String>,
}

/// One identifier occurrence in the file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SymbolOccurrence {
    /// Identifier text.
    pub name: String,
    /// Span of the identifier token.
    pub span: Span,
    /// Resolved definition index, when the name is unambiguous.
    pub definition: Option<usize>,
}

/// Definitions and occurrences of one file.
#[derive(Clone, Debug, Default)]
pub struct SymbolIndex {
    definitions: Vec<SymbolDefinition>,
    occurrences: Vec<SymbolOccurrence>,
}

impl SymbolIndex {
    /// Builds a token-only index from a lossless tree.
    #[must_use]
    pub fn build(tree: &SyntaxTree) -> Self {
        Self::build_with_program(tree, None)
    }

    /// Builds an index, adding hover details from the AST when it is available.
    #[must_use]
    pub fn build_with_program(tree: &SyntaxTree, program: Option<&Program>) -> Self {
        let tokens = tree.tokens();
        let mut definitions = Vec::new();
        let mut occurrences = Vec::new();

        for (index, token) in tokens.iter().enumerate() {
            let Token::Ident(name) = &token.token else {
                continue;
            };
            let kind = definition_kind_before(&tokens, index);
            let definition = kind.map(|kind| {
                definitions.push(SymbolDefinition {
                    name: name.clone(),
                    kind,
                    span: token.span,
                    detail: None,
                });
                definitions.len() - 1
            });
            occurrences.push(SymbolOccurrence {
                name: name.clone(),
                span: token.span,
                definition,
            });
        }

        let mut by_name: HashMap<&str, Vec<usize>> = HashMap::new();
        for (index, definition) in definitions.iter().enumerate() {
            by_name
                .entry(definition.name.as_str())
                .or_default()
                .push(index);
        }
        for occurrence in &mut occurrences {
            if occurrence.definition.is_none()
                && let Some(indices) = by_name.get(occurrence.name.as_str())
                && let [only] = indices.as_slice()
            {
                occurrence.definition = Some(*only);
            }
        }

        if let Some(program) = program {
            for definition in &mut definitions {
                definition.detail = find_detail(program, definition);
            }
        }

        Self {
            definitions,
            occurrences,
        }
    }

    /// Returns every recognised definition.
    #[must_use]
    pub fn definitions(&self) -> &[SymbolDefinition] {
        &self.definitions
    }

    /// Returns every identifier occurrence.
    #[must_use]
    pub fn occurrences(&self) -> &[SymbolOccurrence] {
        &self.occurrences
    }

    /// Returns the occurrence containing `offset`, if any.
    #[must_use]
    pub fn occurrence_at(&self, offset: usize) -> Option<&SymbolOccurrence> {
        self.occurrences
            .iter()
            .find(|occurrence| occurrence.span.start <= offset && offset <= occurrence.span.end)
    }

    /// Resolves the definition for the symbol at `offset`.
    ///
    /// Returns the definition itself when the cursor is on a declaration name,
    /// and an unambiguous same-file definition when it is on a use.
    #[must_use]
    pub fn definition_at(&self, offset: usize) -> Option<&SymbolDefinition> {
        let occurrence = self.occurrence_at(offset)?;
        occurrence
            .definition
            .and_then(|index| self.definitions.get(index))
    }

    /// Returns all occurrence spans of the symbol at `offset`, including the
    /// declaration itself.
    ///
    /// When the name is ambiguous, occurrences are matched by text instead of
    /// by resolved definition; this is still preferable to returning nothing
    /// while editing a file with duplicate local names.
    #[must_use]
    pub fn references_at(&self, offset: usize) -> Vec<Span> {
        let Some(occurrence) = self.occurrence_at(offset) else {
            return Vec::new();
        };
        match occurrence.definition {
            Some(definition) => self
                .occurrences
                .iter()
                .filter(|other| other.definition == Some(definition))
                .map(|other| other.span)
                .collect(),
            None => self
                .occurrences
                .iter()
                .filter(|other| other.name == occurrence.name)
                .map(|other| other.span)
                .collect(),
        }
    }
}

fn spans_to_definition(span: LexSpan, definition: &SymbolDefinition) -> bool {
    // Parser spans often point at the last token of a declaration, so the only
    // reliable containment test is that the declaration ends after the name.
    span.end >= definition.span.end && span.end > span.start
}

fn declares(name: &str, span: LexSpan, definition: &SymbolDefinition) -> bool {
    name == definition.name && spans_to_definition(span, definition)
}

fn find_detail(program: &Program, definition: &SymbolDefinition) -> Option<String> {
    use x_parser::ast::{ClassMember, Declaration};

    for declaration in &program.declarations {
        match declaration {
            Declaration::Function(function)
                if declares(&function.name, function.span, definition) =>
            {
                return Some(function_detail("function", function));
            }
            Declaration::ExternFunction(function)
                if declares(&function.name, function.span, definition) =>
            {
                return Some(extern_function_detail(function));
            }
            Declaration::Variable(variable)
                if variable.simple_name() == Some(definition.name.as_str())
                    && spans_to_definition(variable.span, definition) =>
            {
                return Some(variable_detail(variable));
            }
            Declaration::Class(class) => {
                if declares(&class.name, class.span, definition) {
                    return Some(format!("class {}", class.name));
                }
                for member in &class.members {
                    match member {
                        ClassMember::Method(method)
                            if declares(&method.name, method.span, definition) =>
                        {
                            return Some(function_detail("method", method));
                        }
                        ClassMember::Field(field)
                            if field.simple_name() == Some(definition.name.as_str())
                                && spans_to_definition(field.span, definition) =>
                        {
                            return Some(variable_detail(field));
                        }
                        _ => {}
                    }
                }
            }
            Declaration::Trait(trait_decl) => {
                if declares(&trait_decl.name, trait_decl.span, definition) {
                    return Some(format!("trait {}", trait_decl.name));
                }
                for method in &trait_decl.methods {
                    if declares(&method.name, method.span, definition) {
                        return Some(function_detail("method", method));
                    }
                }
            }
            Declaration::Enum(enumeration)
                if declares(&enumeration.name, enumeration.span, definition) =>
            {
                return Some(format!("enum {}", enumeration.name));
            }
            Declaration::Record(record) if declares(&record.name, record.span, definition) => {
                return Some(format!("record {}", record.name));
            }
            Declaration::Newtype(newtype) if declares(&newtype.name, newtype.span, definition) => {
                return Some(format!("newtype {} = {}", newtype.name, newtype.type_));
            }
            Declaration::TypeAlias(alias) if declares(&alias.name, alias.span, definition) => {
                return Some(format!("type {} = {}", alias.name, alias.type_));
            }
            Declaration::Effect(effect) if declares(&effect.name, effect.span, definition) => {
                return Some(format!("effect {}", effect.name));
            }
            Declaration::Module(module) if declares(&module.name, module.span, definition) => {
                return Some(format!("module {}", module.name));
            }
            _ => {}
        }
    }

    for statement in &program.statements {
        match &statement.node {
            StatementKind::Function(function)
                if declares(&function.name, function.span, definition) =>
            {
                return Some(function_detail("function", function));
            }
            StatementKind::Variable(variable)
                if variable.simple_name() == Some(definition.name.as_str())
                    && spans_to_definition(variable.span, definition) =>
            {
                return Some(variable_detail(variable));
            }
            _ => {}
        }
    }

    None
}

fn function_detail(keyword: &str, function: &x_parser::ast::FunctionDecl) -> String {
    let mut out = format!("{keyword} {}(", function.name);
    let parameters = function
        .parameters
        .iter()
        .map(|parameter| match &parameter.type_annot {
            Some(ty) => format!("{}: {ty}", parameter.name),
            None => parameter.name.clone(),
        })
        .collect::<Vec<_>>()
        .join(", ");
    out.push_str(&parameters);
    out.push(')');
    if let Some(return_type) = &function.return_type {
        out.push_str(" -> ");
        out.push_str(&return_type.to_string());
    }
    if !function.effects.is_empty() {
        out.push_str(" with ");
        out.push_str(
            &function
                .effects
                .iter()
                .map(ToString::to_string)
                .collect::<Vec<_>>()
                .join(", "),
        );
    }
    out
}

fn extern_function_detail(function: &x_parser::ast::ExternFunctionDecl) -> String {
    let mut out = format!("extern {} function {}(", function.abi, function.name);
    let parameters = function
        .parameters
        .iter()
        .map(|parameter| match &parameter.type_annot {
            Some(ty) => format!("{}: {ty}", parameter.name),
            None => parameter.name.clone(),
        })
        .collect::<Vec<_>>()
        .join(", ");
    out.push_str(&parameters);
    out.push(')');
    if let Some(return_type) = &function.return_type {
        out.push_str(" -> ");
        out.push_str(&return_type.to_string());
    }
    out
}

fn variable_detail(variable: &x_parser::ast::VariableDecl) -> String {
    let mut out = String::new();
    if variable.is_constant {
        out.push_str("const ");
    } else if variable.is_mutable {
        out.push_str("let mut ");
    } else {
        out.push_str("let ");
    }
    out.push_str(variable.simple_name().unwrap_or("<pattern>"));
    if let Some(ty) = &variable.type_annot {
        out.push_str(": ");
        out.push_str(&ty.to_string());
    }
    out
}

fn definition_kind_before(tokens: &[&SyntaxToken], index: usize) -> Option<SymbolKind> {
    if index == 0 {
        return None;
    }
    let mut cursor = index;
    while cursor > 0 {
        cursor -= 1;
        match &tokens[cursor].token {
            Token::Mut
            | Token::Mutable
            | Token::Static
            | Token::Final
            | Token::Virtual
            | Token::Override
            | Token::Abstract
            | Token::Public
            | Token::Private
            | Token::Protected
            | Token::Internal => continue,
            token => return keyword_definition_kind(token),
        }
    }
    None
}

fn keyword_definition_kind(token: &Token) -> Option<SymbolKind> {
    match token {
        Token::Function => Some(SymbolKind::Function),
        Token::Let | Token::Val | Token::Var | Token::Const | Token::Constant => {
            Some(SymbolKind::Variable)
        }
        Token::Class
        | Token::Struct
        | Token::Enum
        | Token::Trait
        | Token::Interface
        | Token::Record
        | Token::Newtype
        | Token::Type
        | Token::Effect => Some(SymbolKind::Type),
        Token::Module => Some(SymbolKind::Module),
        _ => None,
    }
}

/// Cached symbol index for a file.
#[derive(Debug)]
pub struct SymbolIndexQuery;

impl QueryDef for SymbolIndexQuery {
    type Key = FileId;
    type Value = Arc<SymbolIndex>;
    const NAME: &'static str = "symbol_index";

    fn compute(cx: &QueryCx<'_>, key: &Self::Key) -> Result<Self::Value, QueryError> {
        let tree = cx.query::<SyntaxTreeQuery>(*key)?;
        let program = match cx.query::<crate::ParseQuery>(*key) {
            Ok(outcome) => outcome.program.clone(),
            Err(QueryError::Compute(_)) => None,
            Err(error) => return Err(error),
        };
        Ok(Arc::new(SymbolIndex::build_with_program(
            &tree,
            program.as_deref(),
        )))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Session;

    fn index(source: &str) -> (Session, FileId, Arc<SymbolIndex>) {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_source(file, source);
        let symbols = session.symbols(file).expect("symbol index");
        (session, file, symbols)
    }

    #[test]
    fn recognizes_exported_function_name_span() {
        let source = "export function add(a: integer) -> integer { a }\n";
        let (_session, _file, symbols) = index(source);
        let definition = symbols
            .definitions()
            .iter()
            .find(|definition| definition.name == "add")
            .expect("add definition");
        assert_eq!(definition.kind, SymbolKind::Function);
        assert_eq!(&source[definition.span.start..definition.span.end], "add");
    }

    #[test]
    fn resolves_use_to_unique_definition() {
        let source = "function add(a: integer) -> integer { a }\nadd(1)\n";
        let (_session, _file, symbols) = index(source);
        let use_offset = source.rfind("add").expect("use offset");
        let definition = symbols
            .definition_at(use_offset)
            .expect("use resolves to definition");
        assert_eq!(definition.name, "add");
        assert_eq!(&source[definition.span.start..definition.span.end], "add");
        assert_eq!(
            symbols.references_at(use_offset).len(),
            2,
            "declaration and use"
        );
    }

    #[test]
    fn ignores_ambiguous_names_for_definition_resolution() {
        let source = "let x = 1\nlet x = 2\nx\n";
        let (_session, _file, symbols) = index(source);
        assert_eq!(
            symbols
                .definitions()
                .iter()
                .filter(|definition| definition.name == "x")
                .count(),
            2
        );
        let use_offset = source.rfind('x').expect("use offset");
        assert!(symbols.definition_at(use_offset).is_none());
        assert_eq!(symbols.references_at(use_offset).len(), 3);
    }

    #[test]
    fn symbol_index_is_cached_until_the_source_changes() {
        let session = Session::new();
        let file = FileId::new(0);
        session.set_source(file, "function one() -> integer { 1 }\n");
        let first = session.symbols(file).expect("first index");
        let second = session.symbols(file).expect("cached index");
        assert!(Arc::ptr_eq(&first, &second));

        session.set_source(file, "function two() -> integer { 2 }\n");
        let third = session.symbols(file).expect("recomputed index");
        assert!(!Arc::ptr_eq(&first, &third));
        assert!(
            third
                .definitions()
                .iter()
                .any(|definition| definition.name == "two")
        );
    }

    #[test]
    fn hover_detail_is_rendered_from_the_ast() {
        let source = "function add(a: integer, b: integer) -> integer { a + b }\nlet total: integer = add(1, 2)\n";
        let (_session, _file, symbols) = index(source);

        let function = symbols
            .definitions()
            .iter()
            .find(|definition| definition.name == "add")
            .expect("add definition");
        assert_eq!(
            function.detail.as_deref(),
            Some("function add(a: Int, b: Int) -> Int")
        );

        let variable = symbols
            .definitions()
            .iter()
            .find(|definition| definition.name == "total")
            .expect("total definition");
        assert_eq!(variable.detail.as_deref(), Some("let total: Int"));
    }

    #[test]
    fn symbol_index_survives_parse_errors_without_detail() {
        let source = "function broken( {\n";
        let (_session, _file, symbols) = index(source);
        let definition = symbols
            .definitions()
            .iter()
            .find(|definition| definition.name == "broken")
            .expect("token-level definition");
        assert_eq!(definition.kind, SymbolKind::Function);
        assert!(definition.detail.is_none());
    }
}

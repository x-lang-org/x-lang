//! Code completion handler

use std::sync::LazyLock;

use lsp_types::{
    request::Completion, CompletionItem, CompletionItemKind, CompletionList, InsertTextMode,
};

use crate::server::LspServer;

// Cached static completion data - computed once at startup
static KEYWORDS_COMPLETIONS: LazyLock<Vec<CompletionItem>> = LazyLock::new(|| {
    vec![
        "needs", "given", "wait", "when", "is", "can", "atomic", "fn", "func", "function", "let",
        "var", "const", "if", "else", "while", "for", "loop", "match", "return", "break",
        "continue", "struct", "enum", "type", "impl", "trait", "use", "mod", "pub", "mut", "ref",
        "self", "Self", "true", "false", "null", "None", "Some", "Ok", "Err",
    ]
    .iter()
    .map(|k| CompletionItem {
        label: k.to_string(),
        kind: Some(CompletionItemKind::KEYWORD),
        insert_text: Some(k.to_string()),
        ..Default::default()
    })
    .collect()
});

static TYPES_COMPLETIONS: LazyLock<Vec<CompletionItem>> = LazyLock::new(|| {
    vec![
        "int", "i8", "i16", "i32", "i64", "isize", "uint", "u8", "u16", "u32", "u64", "usize",
        "float", "f32", "f64", "bool", "string", "char", "void", "never", "any",
    ]
    .iter()
    .map(|t| CompletionItem {
        label: t.to_string(),
        kind: Some(CompletionItemKind::TYPE_PARAMETER),
        insert_text: Some(t.to_string()),
        ..Default::default()
    })
    .collect()
});

static BUILTIN_FUNCTIONS_COMPLETIONS: LazyLock<Vec<CompletionItem>> = LazyLock::new(|| {
    vec![
        ("print", "print($0)"),
        ("println", "println($0)"),
        ("dbg", "dbg!($0)"),
        ("panic", "panic!($0)"),
        ("assert", "assert!($0)"),
        ("assert_eq", "assert_eq!($0, $1)"),
        ("len", "len($0)"),
        ("push", "push($0)"),
        ("pop", "pop()"),
        ("insert", "insert($0, $1)"),
        ("remove", "remove($0)"),
        ("get", "get($0)"),
        ("parse", "parse::<$0>($1)"),
        ("to_string", "to_string()"),
        ("to_int", "to_int()"),
        ("to_float", "to_float()"),
    ]
    .iter()
    .map(|(name, insert)| CompletionItem {
        label: name.to_string(),
        kind: Some(CompletionItemKind::FUNCTION),
        insert_text: Some(insert.to_string()),
        insert_text_mode: Some(InsertTextMode::AS_IS),
        ..Default::default()
    })
    .collect()
});

/// Register completion handler with the server
pub fn register(server: &mut LspServer) {
    let workspace = server.workspace();
    server.register_request_handler::<Completion>(move |req| {
        let params: lsp_types::CompletionParams = serde_json::from_value(req.params)?;
        let uri = params.text_document_position.text_document.uri;
        let _position = params.text_document_position.position;

        let mut items = Vec::new();

        if let Some(doc) = workspace.get_document(&uri) {
            // Add cached static completions
            items.extend(KEYWORDS_COMPLETIONS.iter().cloned());
            items.extend(TYPES_COMPLETIONS.iter().cloned());
            items.extend(BUILTIN_FUNCTIONS_COMPLETIONS.iter().cloned());

            // Add symbols from current file
            let local_items = get_symbol_completions(&doc);
            let local_names: std::collections::HashSet<String> =
                local_items.iter().map(|item| item.label.clone()).collect();
            items.extend(local_items);
            items.extend(
                get_prelude_completions(&doc)
                    .into_iter()
                    .filter(|item| !local_names.contains(&item.label)),
            );
        }

        let result = CompletionList {
            is_incomplete: false,
            items,
        };

        let resp = lsp_server::Response::new_ok(req.id, result);
        Ok(resp)
    });
}

/// Get symbol completions from the driver's query-cached symbol index.
fn get_symbol_completions(doc: &crate::state::Document) -> Vec<CompletionItem> {
    let Some(symbols) = doc.symbols() else {
        return Vec::new();
    };

    let mut seen = std::collections::HashSet::new();
    symbols
        .definitions()
        .iter()
        .filter(|definition| seen.insert(definition.name.clone()))
        .filter_map(|definition| {
            let kind = match definition.kind {
                x_driver::SymbolKind::Function => CompletionItemKind::FUNCTION,
                x_driver::SymbolKind::Variable => CompletionItemKind::VARIABLE,
                x_driver::SymbolKind::Type => CompletionItemKind::CLASS,
                x_driver::SymbolKind::Module => CompletionItemKind::MODULE,
                x_driver::SymbolKind::Other => return None,
            };
            let insert_text = if definition.kind == x_driver::SymbolKind::Function {
                format!("{}(", definition.name)
            } else {
                definition.name.clone()
            };
            Some(CompletionItem {
                label: definition.name.clone(),
                kind: Some(kind),
                detail: definition.detail.clone(),
                insert_text: Some(insert_text),
                insert_text_mode: Some(InsertTextMode::AS_IS),
                ..Default::default()
            })
        })
        .collect()
}

/// Offers prelude functions through the driver's interface query.
fn get_prelude_completions(doc: &crate::state::Document) -> Vec<CompletionItem> {
    let Some(prelude) = doc.prelude_interface() else {
        return Vec::new();
    };
    prelude
        .interface
        .functions
        .iter()
        .map(|function| {
            let parameters = function
                .parameters
                .iter()
                .map(|parameter| match &parameter.ty {
                    Some(ty) => format!("{}: {ty}", parameter.name),
                    None => parameter.name.clone(),
                })
                .collect::<Vec<_>>()
                .join(", ");
            let mut detail = format!("function {}({parameters})", function.name);
            if let Some(return_type) = &function.return_type {
                detail.push_str(" -> ");
                detail.push_str(&return_type.render());
            }
            CompletionItem {
                label: function.name.clone(),
                kind: Some(CompletionItemKind::FUNCTION),
                detail: Some(detail),
                insert_text: Some(format!("{}(", function.name)),
                insert_text_mode: Some(InsertTextMode::AS_IS),
                ..Default::default()
            }
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::state::Document;

    fn document(source: &str) -> Document {
        Document::new(
            lsp_types::Url::parse("file:///tmp/completion.x").expect("valid uri"),
            source.to_string(),
            1,
        )
    }

    #[test]
    fn offers_file_symbols_with_hover_detail() {
        let doc =
            document("function add(a: integer) -> integer { a }\nlet total: integer = add(1)\n");
        let items = get_symbol_completions(&doc);

        let function = items
            .iter()
            .find(|item| item.label == "add")
            .expect("add completion");
        assert_eq!(function.kind, Some(CompletionItemKind::FUNCTION));
        assert_eq!(
            function.detail.as_deref(),
            Some("function add(a: Int) -> Int")
        );
        assert_eq!(function.insert_text.as_deref(), Some("add("));

        let variable = items
            .iter()
            .find(|item| item.label == "total")
            .expect("total completion");
        assert_eq!(variable.kind, Some(CompletionItemKind::VARIABLE));
    }

    #[test]
    fn offers_token_level_symbols_during_parse_errors() {
        let doc = document("function broken( {\n");
        let items = get_symbol_completions(&doc);
        assert!(items.iter().any(|item| item.label == "broken"), "{items:?}");
    }

    #[test]
    fn offers_prelude_functions() {
        let doc = document("println(\"hi\")\n");
        let items = get_prelude_completions(&doc);
        let println = items
            .iter()
            .find(|item| item.label == "println")
            .expect("prelude println completion");
        assert_eq!(println.kind, Some(CompletionItemKind::FUNCTION));
        assert!(
            println
                .detail
                .as_deref()
                .is_some_and(|detail| detail.starts_with("function println(message: String)")),
            "{:?}",
            println.detail
        );
    }
}

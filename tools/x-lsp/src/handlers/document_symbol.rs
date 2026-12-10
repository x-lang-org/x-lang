//! Document symbols handler (Outline)

#![allow(deprecated)] // SymbolInformation::deprecated is deprecated in favor of tags

use lsp_types::{Location, Range, SymbolInformation};

use crate::server::LspServer;
use crate::utils;

/// Register document symbol handler with the server
pub fn register(server: &mut LspServer) {
    let workspace = server.workspace();
    server.register_request_handler::<lsp_types::request::DocumentSymbolRequest>(move |req| {
        let params: lsp_types::DocumentSymbolParams = serde_json::from_value(req.params)?;
        let uri = params.text_document.uri;

        if let Some(doc) = workspace.get_document(&uri) {
            let symbols = get_symbols_for_document(&doc);

            let resp = lsp_server::Response::new_ok(req.id, symbols);
            return Ok(resp);
        }

        let resp = lsp_server::Response::new_ok(req.id, Vec::<SymbolInformation>::new());
        Ok(resp)
    });
}

/// Returns the document outline from the driver's symbol query.
///
/// Using the symbol index instead of the AST keeps the outline available while
/// the file is mid-edit and gives each entry the exact name span.
fn get_symbols_for_document(doc: &crate::state::Document) -> Vec<SymbolInformation> {
    let Some(symbols) = doc.symbols() else {
        return Vec::new();
    };
    let content = doc.content();
    symbols
        .definitions()
        .iter()
        .filter_map(|definition| {
            Some(SymbolInformation {
                name: definition.name.clone(),
                kind: lsp_symbol_kind(definition.kind)?,
                location: Location {
                    uri: doc.uri().clone(),
                    range: Range {
                        start: utils::offset_to_position(definition.span.start, content),
                        end: utils::offset_to_position(definition.span.end, content),
                    },
                },
                container_name: None,
                tags: None,
                deprecated: None,
            })
        })
        .collect()
}

fn lsp_symbol_kind(kind: x_driver::SymbolKind) -> Option<lsp_types::SymbolKind> {
    match kind {
        x_driver::SymbolKind::Function => Some(lsp_types::SymbolKind::FUNCTION),
        x_driver::SymbolKind::Variable => Some(lsp_types::SymbolKind::VARIABLE),
        x_driver::SymbolKind::Type => Some(lsp_types::SymbolKind::CLASS),
        x_driver::SymbolKind::Module => Some(lsp_types::SymbolKind::MODULE),
        x_driver::SymbolKind::Other => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::state::Document;

    fn document(source: &str) -> Document {
        Document::new(
            lsp_types::Url::parse("file:///tmp/outline.x").expect("valid uri"),
            source.to_string(),
            1,
        )
    }

    #[test]
    fn outline_uses_exact_name_spans() {
        let doc =
            document("export function add(a: integer) -> integer { a }\nlet total = add(1)\n");
        let outline = get_symbols_for_document(&doc);
        assert_eq!(outline.len(), 2);
        assert_eq!(outline[0].name, "add");
        assert_eq!(outline[0].location.range.start.line, 0);
        assert_eq!(outline[0].location.range.start.character, 16);
        assert_eq!(outline[0].location.range.end.character, 19);
        assert_eq!(outline[1].name, "total");
        assert_eq!(outline[1].kind, lsp_types::SymbolKind::VARIABLE);
    }
}

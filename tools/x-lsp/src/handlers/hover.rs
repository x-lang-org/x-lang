//! Hover provider handler

use lsp_types::{request::HoverRequest, Hover, HoverContents, MarkedString, Range};

use crate::server::LspServer;
use crate::utils;

/// Register hover handler with the server
pub fn register(server: &mut LspServer) {
    let workspace = server.workspace();
    server.register_request_handler::<HoverRequest>(move |req| {
        let params: lsp_types::HoverParams = serde_json::from_value(req.params)?;
        let uri = params.text_document_position_params.text_document.uri;
        let position = params.text_document_position_params.position;

        if let Some(doc) = workspace.get_document(&uri) {
            let content = doc.content();
            let offset = utils::position_to_offset(&position, content);

            if let Some(hover_info) = get_hover_info(&doc, offset) {
                let resp = lsp_server::Response::new_ok(req.id, hover_info);
                return Ok(resp);
            }
        }

        // Return null if no hover info available
        let resp = lsp_server::Response::new_ok(req.id, Option::<Hover>::None);
        Ok(resp)
    });
}

/// Returns hover text for the symbol at `offset`.
///
/// Definitions and their rendered declarations come from the driver's cached
/// symbol query; the hover range covers the identifier under the cursor.
fn get_hover_info(doc: &crate::state::Document, offset: usize) -> Option<Hover> {
    let symbols = doc.symbols()?;
    let occurrence = symbols.occurrence_at(offset)?;
    let definition = occurrence
        .definition
        .and_then(|index| symbols.definitions().get(index))?;
    let text = definition
        .detail
        .clone()
        .unwrap_or_else(|| fallback_detail(definition.kind, &definition.name));
    let content = doc.content();

    Some(Hover {
        contents: HoverContents::Scalar(MarkedString::String(text)),
        range: Some(Range {
            start: utils::offset_to_position(occurrence.span.start, content),
            end: utils::offset_to_position(occurrence.span.end, content),
        }),
    })
}

fn fallback_detail(kind: x_driver::SymbolKind, name: &str) -> String {
    let keyword = match kind {
        x_driver::SymbolKind::Function => "function",
        x_driver::SymbolKind::Variable => "let",
        x_driver::SymbolKind::Type => "type",
        x_driver::SymbolKind::Module => "module",
        x_driver::SymbolKind::Other => "name",
    };
    format!("{keyword} {name}")
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::state::Document;

    fn document(source: &str) -> Document {
        Document::new(
            lsp_types::Url::parse("file:///tmp/hover.x").expect("valid uri"),
            source.to_string(),
            1,
        )
    }

    fn hover_text(hover: &Hover) -> &str {
        match &hover.contents {
            HoverContents::Scalar(MarkedString::String(text)) => text,
            other => panic!("expected string hover, got {other:?}"),
        }
    }

    #[test]
    fn hovers_function_use_with_signature() {
        let source = "function add(a: integer, b: integer) -> integer { a + b }\nadd(1, 2)\n";
        let doc = document(source);
        let offset = doc.content().rfind("add").expect("use");

        let hover = get_hover_info(&doc, offset).expect("hover");
        assert_eq!(hover_text(&hover), "function add(a: Int, b: Int) -> Int");
        assert_eq!(hover.range.expect("range").start.line, 1);
    }

    #[test]
    fn hovers_variable_annotation() {
        let source = "let total: integer = 1\ntotal\n";
        let doc = document(source);
        let offset = doc.content().rfind("total").expect("use");

        let hover = get_hover_info(&doc, offset).expect("hover");
        assert_eq!(hover_text(&hover), "let total: Int");
    }

    #[test]
    fn returns_none_outside_identifiers() {
        let doc = document("let answer = 1\n");
        assert!(get_hover_info(&doc, 0).is_none());
        assert!(get_hover_info(&doc, doc.content().len()).is_none());
    }
}

//! Find references handler

use lsp_types::{request::References, Location, Range};

use crate::server::LspServer;
use crate::utils;

/// Register references handler with the server
pub fn register(server: &mut LspServer) {
    let workspace = server.workspace();
    server.register_request_handler::<References>(move |req| {
        let params: lsp_types::ReferenceParams = serde_json::from_value(req.params)?;
        let uri = params.text_document_position.text_document.uri;
        let position = params.text_document_position.position;

        if let Some(doc) = workspace.get_document(&uri) {
            let content = doc.content();
            let offset = utils::position_to_offset(&position, content);

            let references = find_references(&doc, offset);
            let resp = lsp_server::Response::new_ok(req.id, references);
            return Ok(resp);
        }

        // No references found
        let resp = lsp_server::Response::new_ok(req.id, Vec::<Location>::new());
        Ok(resp)
    });
}

/// Returns every occurrence of the symbol at `offset`, declaration included.
///
/// The driver's symbol index resolves identifier tokens by name; ambiguous
/// names fall back to text matching so references remain useful while editing.
fn find_references(doc: &crate::state::Document, offset: usize) -> Vec<Location> {
    let Some(symbols) = doc.symbols() else {
        return Vec::new();
    };
    let content = doc.content();
    symbols
        .references_at(offset)
        .into_iter()
        .map(|span| Location {
            uri: doc.uri().clone(),
            range: Range {
                start: utils::offset_to_position(span.start, content),
                end: utils::offset_to_position(span.end, content),
            },
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::state::Document;

    fn document(source: &str) -> Document {
        Document::new(
            lsp_types::Url::parse("file:///tmp/references.x").expect("valid uri"),
            source.to_string(),
            1,
        )
    }

    #[test]
    fn finds_declaration_and_uses() {
        let source = "function add(a: integer) -> integer { a }\nadd(1)\nadd(2)\n";
        let doc = document(source);
        let offset = doc.content().rfind("add").expect("use");

        let references = find_references(&doc, offset);
        assert_eq!(references.len(), 3);
        assert_eq!(references[0].range.start.line, 0);
        assert_eq!(references[0].range.start.character, 9);
        assert_eq!(references[1].range.start.line, 1);
        assert_eq!(references[2].range.start.line, 2);
    }

    #[test]
    fn ambiguous_names_still_return_text_matches() {
        let source = "let value = 1\nlet value = 2\nvalue\n";
        let doc = document(source);
        let offset = doc.content().rfind("value").expect("use");

        let references = find_references(&doc, offset);
        assert_eq!(references.len(), 3);
    }
}

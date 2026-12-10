//! Go to definition handler

use lsp_types::{request::GotoDefinition, Location, Range};

use crate::server::LspServer;
use crate::utils;

/// Register definition handler with the server
pub fn register(server: &mut LspServer) {
    let workspace = server.workspace();
    server.register_request_handler::<GotoDefinition>(move |req| {
        let params: lsp_types::GotoDefinitionParams = serde_json::from_value(req.params)?;
        let uri = params.text_document_position_params.text_document.uri;
        let position = params.text_document_position_params.position;

        if let Some(doc) = workspace.get_document(&uri) {
            let content = doc.content();
            let offset = utils::position_to_offset(&position, content);

            if let Some(location) = find_definition(&doc, offset) {
                let resp = lsp_server::Response::new_ok(req.id, Some(location));
                return Ok(resp);
            }
        }

        // No definition found
        let resp = lsp_server::Response::new_ok(req.id, Option::<Location>::None);
        Ok(resp)
    });
}

/// Resolves the definition at `offset` through the driver's symbol query.
///
/// The query is built from the lossless syntax tree, so it does not require a
/// successful parse and stays valid mid-edit.
fn find_definition(doc: &crate::state::Document, offset: usize) -> Option<Location> {
    let symbols = doc.symbols()?;
    let definition = symbols.definition_at(offset)?;
    Some(location_for_span(doc, definition.span))
}

fn location_for_span(doc: &crate::state::Document, span: x_base::Span) -> Location {
    let content = doc.content();
    Location {
        uri: doc.uri().clone(),
        range: Range {
            start: utils::offset_to_position(span.start, content),
            end: utils::offset_to_position(span.end, content),
        },
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::state::Document;

    fn document(source: &str) -> Document {
        Document::new(
            lsp_types::Url::parse("file:///tmp/definition.x").expect("valid uri"),
            source.to_string(),
            1,
        )
    }

    #[test]
    fn resolves_use_to_function_definition() {
        let source = "function add(a: integer) -> integer { a }\nadd(1)\n";
        let doc = document(source);
        let offset = doc.content().rfind("add").expect("use");

        let location = find_definition(&doc, offset).expect("definition");
        assert_eq!(location.uri, *doc.uri());
        assert_eq!(location.range.start.line, 0);
        assert_eq!(
            location.range.start.character, 9,
            "the name, not the `function` keyword"
        );
        assert_eq!(location.range.end.character, 12);
    }

    #[test]
    fn returns_none_outside_identifiers() {
        let doc = document("function add() -> integer { 1 }\n");
        assert!(find_definition(&doc, 0).is_none());
    }
}

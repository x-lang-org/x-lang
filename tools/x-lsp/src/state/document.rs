//! Document state management

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use anyhow::Result;
use lsp_types::Url;
use x_base::FileId;
use x_driver::{DiskModuleLoader, Session};
use x_lexer::{span::Span, token::Token};
use x_parser::ast::Program;

/// Type check error with span information
#[derive(Debug, Clone)]
pub struct TypeCheckError {
    /// Error message
    pub message: String,
    /// Span of the error
    pub span: Option<Span>,
}

/// Represents an open text document in the workspace
#[derive(Debug, Clone)]
pub struct Document {
    /// Document URI
    uri: Url,
    /// Current content of the document
    content: String,
    /// Version number from LSP
    version: i32,
    /// Whether the document needs re-parsing
    dirty: bool,
    /// Parsed tokens (cached)
    tokens: Option<Vec<(Token, Span)>>,
    /// Parsed AST (cached)
    ast: Option<Arc<Program>>,
    /// Last parse error message
    parse_error: Option<String>,
    /// Span of the last parse error, when available
    parse_error_span: Option<Span>,
    /// Type check errors
    type_errors: Vec<TypeCheckError>,
    /// Driver session shared by clones of this document (cache + diagnostics)
    session: Arc<Session>,
    /// File id inside `session`
    file: FileId,
}

/// Locates the standard library shipped with the toolchain.
///
/// Mirrors the CLI's discovery order (`X_ROOT`, cwd, executable ancestors,
/// `CARGO_MANIFEST_DIR`) without installation-specific overrides. The lookup
/// runs once per process; every document only needs the resulting directory.
fn discover_stdlib_dir() -> Option<PathBuf> {
    static DISCOVERED: OnceLock<Option<PathBuf>> = OnceLock::new();
    DISCOVERED
        .get_or_init(|| {
            let mut candidates = Vec::new();

            if let Ok(root) = std::env::var("X_ROOT") {
                candidates.push(PathBuf::from(root).join("library/stdlib"));
            }

            if let Ok(cwd) = std::env::current_dir() {
                candidates.extend(
                    cwd.ancestors()
                        .take(6)
                        .map(|ancestor| ancestor.join("library/stdlib")),
                );
            }

            if let Ok(exe) = std::env::current_exe() {
                if let Some(dir) = exe.parent() {
                    candidates.extend(
                        dir.ancestors()
                            .take(6)
                            .map(|ancestor| ancestor.join("library/stdlib")),
                    );
                }
            }

            if let Ok(manifest_dir) = std::env::var("CARGO_MANIFEST_DIR") {
                candidates.push(PathBuf::from(manifest_dir).join("../../library/stdlib"));
            }

            candidates
                .into_iter()
                .find(|dir| dir.join("prelude.x").exists())
        })
        .clone()
}

/// Wires the standard-library prelude and project-local imports into `session`.
///
/// This keeps LSP diagnostics aligned with `x check`: without a loader the
/// prelude is never injected, so every `println` looks undefined. When the
/// standard library cannot be found (e.g. an isolated installation) the
/// session keeps working on the bare file instead of failing.
fn configure_module_loader(session: &Session, uri: &Url) {
    let Some(stdlib_dir) = discover_stdlib_dir() else {
        return;
    };
    let project_dir = uri
        .to_file_path()
        .ok()
        .and_then(|path| path.parent().map(PathBuf::from))
        .unwrap_or_else(|| PathBuf::from("."));
    session.set_module_loader(Arc::new(DiskModuleLoader::new(stdlib_dir, project_dir)));
}

impl Document {
    /// Create a new document
    pub fn new(uri: Url, content: String, version: i32) -> Self {
        let session = Arc::new(Session::new());
        let file = FileId::new(0);
        session.set_source(file, content.clone());
        configure_module_loader(&session, &uri);

        let mut doc = Self {
            uri,
            content,
            version,
            dirty: true,
            tokens: None,
            ast: None,
            parse_error: None,
            parse_error_span: None,
            type_errors: Vec::new(),
            session,
            file,
        };

        // Parse immediately on creation
        let _ = doc.ensure_parsed();
        doc
    }

    /// Update document content and mark as dirty (lazy parsing)
    pub fn update(&mut self, content: String, version: i32) {
        self.content = content;
        self.version = version;
        self.dirty = true;
        // Invalidate the driver's memoized chain for this file.
        self.session.set_source(self.file, self.content.clone());
        // Clear cached results - will be re-populated on next parse
        self.tokens = None;
        self.ast = None;
        self.parse_error = None;
        self.parse_error_span = None;
        self.type_errors.clear();
    }

    /// Parse the document if it has been marked as dirty
    pub fn ensure_parsed(&mut self) -> Result<()> {
        if !self.dirty {
            return Ok(());
        }
        self.parse()
    }

    /// Check if the document needs parsing
    pub fn is_dirty(&self) -> bool {
        self.dirty
    }

    /// Parse the document content into tokens and AST
    pub fn parse(&mut self) -> Result<()> {
        self.dirty = false;

        // Lexical analysis (tokens are kept for syntax highlighting).
        let lexer = x_lexer::new_lexer(&self.content);
        let mut tokens = Vec::new();
        let mut lex_error = None;

        for result in lexer {
            match result {
                Ok((token, span)) => {
                    tokens.push((token, span));
                }
                Err(e) => {
                    lex_error = Some(e);
                    break;
                }
            }
        }

        if let Some(e) = lex_error {
            self.parse_error = Some(e.to_string());
            return Err(anyhow::anyhow!(e));
        }

        self.tokens = Some(tokens);

        // Parse and type check through the driver so diagnostics match `x check`
        // and repeated requests reuse the memoized chain.
        let outcome = self
            .session
            .parse_outcome(self.file)
            .map_err(|error| anyhow::anyhow!(error.to_string()))?;

        if let Some(failure) = &outcome.failure {
            self.ast = None;
            self.parse_error = Some(failure.message.clone());
            self.parse_error_span = failure.span.map(|span| Span::new(span.start, span.end));
            self.type_errors.clear();
            return Err(anyhow::anyhow!(failure.message.clone()));
        }

        self.ast = outcome.program.clone();
        self.parse_error = None;
        self.parse_error_span = None;

        self.type_errors.clear();
        match self.session.check_outcome(self.file) {
            Ok(check) => {
                if let Some(error) = &check.failure {
                    self.type_errors.push(TypeCheckError {
                        message: error.to_string(),
                        span: Some(error.span()),
                    });
                }
            }
            Err(error) => {
                self.type_errors.push(TypeCheckError {
                    message: error.to_string(),
                    span: None,
                });
            }
        }

        Ok(())
    }

    /// Get document URI
    pub fn uri(&self) -> &Url {
        &self.uri
    }

    /// Get document content
    pub fn content(&self) -> &str {
        &self.content
    }

    /// Get document version
    pub fn version(&self) -> i32 {
        self.version
    }

    /// Get parsed tokens (if available)
    pub fn tokens(&self) -> Option<&[(Token, Span)]> {
        self.tokens.as_deref()
    }

    /// Get parsed AST (if available)
    pub fn ast(&self) -> Option<&Arc<Program>> {
        self.ast.as_ref()
    }

    /// Get parse error message (if any)
    pub fn parse_error(&self) -> Option<&String> {
        self.parse_error.as_ref()
    }

    /// Get the span of the parse error (if any)
    pub fn parse_error_span(&self) -> Option<Span> {
        self.parse_error_span
    }

    /// Get type check errors
    pub fn type_errors(&self) -> &[TypeCheckError] {
        &self.type_errors
    }

    /// Returns the driver's query-cached symbol index for this document.
    ///
    /// Built from the lossless syntax tree, so it remains available while the
    /// file has parse errors (the usual state during an edit).
    pub fn symbols(&self) -> Option<Arc<x_driver::SymbolIndex>> {
        self.session.symbols(self.file).ok()
    }

    /// Returns the prelude interface used for completion and hover of stdlib
    /// functions.
    pub fn prelude_interface(&self) -> Option<Arc<x_driver::ModuleInterface>> {
        self.session.prelude_interface().ok()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn file_uri(name: &str) -> Url {
        Url::parse(&format!("file:///tmp/{name}")).expect("valid file uri")
    }

    #[test]
    fn discovers_repository_stdlib() {
        let stdlib = discover_stdlib_dir().expect("repository stdlib is discoverable");
        assert!(stdlib.join("prelude.x").exists());
    }

    #[test]
    fn document_sees_prelude_symbols() {
        let doc = Document::new(
            file_uri("lsp_prelude_check.x"),
            "println(\"hi\")\n".to_string(),
            1,
        );
        assert!(doc.parse_error().is_none(), "{:?}", doc.parse_error());
        assert!(doc.type_errors().is_empty(), "{:?}", doc.type_errors());
    }
}

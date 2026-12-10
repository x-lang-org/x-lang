//! XCA2 base layer.
//!
//! This crate is the bottom of the compiler dependency graph: it must not depend
//! on any other X crate. It provides the small, stable vocabulary shared by the
//! query engine, the syntax layer, and the semantic layers:
//!
//! - [`FileId`] — stable, compact identifier for a source file.
//! - [`Span`] — byte range in a source file, with line/column and snippet helpers.
//! - [`Diagnostic`] — structured error/warning with an optional file and span.
//! - [`Interner`] — deterministic string interning for identifiers and literals.
//! - [`CancellationToken`] — cooperative cancellation flag polled by long stages.
//!
//! Keep this crate dependency-free and policy-light. In particular, do not add
//! filesystem, parser, or query-engine concepts here.

use std::collections::HashMap;
use std::fmt;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

/// Stable identifier for a source file.
///
/// The numeric value is an input identity, not an index into a particular
/// collection. Callers that need an index should use [`FileId::index`].
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct FileId(u32);

impl FileId {
    /// Creates a file id from its raw representation.
    #[must_use]
    pub const fn new(raw: u32) -> Self {
        Self(raw)
    }

    /// Returns the raw representation.
    #[must_use]
    pub const fn raw(self) -> u32 {
        self.0
    }

    /// Returns the id as a `usize` for indexing.
    ///
    /// X targets hosts with at least 32-bit pointers; the fallback keeps the
    /// conversion total on exotic targets without panicking.
    #[must_use]
    pub fn index(self) -> usize {
        usize::try_from(self.0).unwrap_or(usize::MAX)
    }
}

impl fmt::Display for FileId {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "file#{}", self.0)
    }
}

/// Byte range in a source file.
///
/// `start` and `end` are byte offsets and are not required to be char
/// boundaries; helpers clamp them when slicing.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Span {
    /// Inclusive start byte offset.
    pub start: usize,
    /// Exclusive end byte offset.
    pub end: usize,
}

impl Span {
    /// Creates a span from byte offsets.
    #[must_use]
    pub const fn new(start: usize, end: usize) -> Self {
        Self { start, end }
    }

    /// Creates an empty span at `offset`.
    #[must_use]
    pub const fn empty(offset: usize) -> Self {
        Self {
            start: offset,
            end: offset,
        }
    }

    /// Returns the byte length of the span.
    #[must_use]
    pub const fn len(self) -> usize {
        self.end.saturating_sub(self.start)
    }

    /// Returns whether the span is empty.
    #[must_use]
    pub const fn is_empty(self) -> bool {
        self.start >= self.end
    }

    /// Returns the smallest span covering both inputs.
    #[must_use]
    pub fn merge(self, other: Self) -> Self {
        Self {
            start: self.start.min(other.start),
            end: self.end.max(other.end),
        }
    }

    /// Returns whether `offset` lies inside the span.
    #[must_use]
    pub const fn contains(self, offset: usize) -> bool {
        offset >= self.start && offset < self.end
    }

    /// Converts the start offset to a 1-based `(line, column)` pair.
    #[must_use]
    pub fn line_col(self, source: &str) -> (usize, usize) {
        let offset = clamp_to_char_boundary(source, self.start.min(source.len()));
        let head = &source[..offset];
        let line = head.split('\n').count().max(1);
        let line_start = head.rfind('\n').map_or(0, |index| index + 1);
        let column = offset.saturating_sub(line_start).saturating_add(1);
        (line, column)
    }

    /// Returns the source text covered by the span, clamped to char boundaries.
    #[must_use]
    pub fn snippet(self, source: &str) -> &str {
        let start = clamp_to_char_boundary(source, self.start.min(source.len()));
        let end = clamp_to_char_boundary(source, self.end.min(source.len())).max(start);
        &source[start..end]
    }
}

impl fmt::Display for Span {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}..{}", self.start, self.end)
    }
}

fn clamp_to_char_boundary(source: &str, offset: usize) -> usize {
    let mut clamped = offset.min(source.len());
    while clamped > 0 && !source.is_char_boundary(clamped) {
        clamped -= 1;
    }
    clamped
}

/// Interned string identifier.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Symbol(usize);

impl Symbol {
    /// Returns the raw representation.
    #[must_use]
    pub const fn raw(self) -> usize {
        self.0
    }
}

/// Deterministic string interner.
///
/// Interning is append-only: symbols stay valid for the lifetime of the
/// interner. The implementation intentionally uses a plain `HashMap` so the
/// query engine does not inherit a global hash-consing policy.
#[derive(Clone, Debug, Default)]
pub struct Interner {
    strings: Vec<String>,
    lookup: HashMap<String, Symbol>,
}

impl Interner {
    /// Creates an empty interner.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Creates an empty interner with pre-allocated capacity.
    #[must_use]
    pub fn with_capacity(capacity: usize) -> Self {
        Self {
            strings: Vec::with_capacity(capacity),
            lookup: HashMap::with_capacity(capacity),
        }
    }

    /// Returns the number of interned strings.
    #[must_use]
    pub fn len(&self) -> usize {
        self.strings.len()
    }

    /// Returns whether the interner is empty.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.strings.is_empty()
    }

    /// Interns `text` and returns its stable symbol.
    pub fn intern(&mut self, text: &str) -> Symbol {
        if let Some(&symbol) = self.lookup.get(text) {
            return symbol;
        }
        let symbol = Symbol(self.strings.len());
        let owned = text.to_owned();
        self.strings.push(owned.clone());
        self.lookup.insert(owned, symbol);
        symbol
    }

    /// Returns the text for `symbol`, or `None` if it was not produced by this interner.
    #[must_use]
    pub fn resolve(&self, symbol: Symbol) -> Option<&str> {
        self.strings.get(symbol.0).map(String::as_str)
    }

    /// Returns whether `text` is already interned.
    #[must_use]
    pub fn contains(&self, text: &str) -> bool {
        self.lookup.contains_key(text)
    }
}

/// Cooperative cancellation flag shared by compiler stages.
///
/// Long-running stages (parser, type checker, query workers) poll the token at
/// item boundaries and abort with their own cancelled error. The token only
/// records the request; each stage decides how quickly it observes it.
///
/// Cloning is cheap and all clones observe the same flag.
#[derive(Clone, Debug, Default)]
pub struct CancellationToken {
    flag: Arc<AtomicBool>,
}

impl CancellationToken {
    /// Creates a fresh, non-cancelled token.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Requests cancellation; later polls return `true`.
    pub fn cancel(&self) {
        self.flag.store(true, Ordering::SeqCst);
    }

    /// Clears a previous cancellation request.
    pub fn clear(&self) {
        self.flag.store(false, Ordering::SeqCst);
    }

    /// Returns whether cancellation was requested.
    #[must_use]
    pub fn is_cancelled(&self) -> bool {
        self.flag.load(Ordering::SeqCst)
    }

    /// Returns [`Cancelled`] if cancellation was requested.
    pub fn check(&self) -> Result<(), Cancelled> {
        if self.is_cancelled() {
            Err(Cancelled)
        } else {
            Ok(())
        }
    }
}

/// Stage-level cancellation error.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Cancelled;

impl fmt::Display for Cancelled {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("operation cancelled")
    }
}

impl std::error::Error for Cancelled {}

/// Severity of a diagnostic.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Severity {
    /// Compilation cannot continue.
    Error,
    /// Suspicious code; compilation continues.
    Warning,
    /// Informational note attached to a diagnostic.
    Info,
    /// Secondary note, usually a fix suggestion.
    Note,
}

/// Structured compiler diagnostic.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Diagnostic {
    /// Severity of the diagnostic.
    pub severity: Severity,
    /// Stable diagnostic code, e.g. `E0308`.
    pub code: Option<&'static str>,
    /// Human-readable message.
    pub message: String,
    /// File the diagnostic belongs to, if known.
    pub file: Option<FileId>,
    /// Source range, if known.
    pub span: Option<Span>,
}

impl Diagnostic {
    /// Creates a diagnostic with no file or span.
    #[must_use]
    pub fn new(severity: Severity, message: impl Into<String>) -> Self {
        Self {
            severity,
            code: None,
            message: message.into(),
            file: None,
            span: None,
        }
    }

    /// Creates an error diagnostic.
    #[must_use]
    pub fn error(message: impl Into<String>) -> Self {
        Self::new(Severity::Error, message)
    }

    /// Creates a warning diagnostic.
    #[must_use]
    pub fn warning(message: impl Into<String>) -> Self {
        Self::new(Severity::Warning, message)
    }

    /// Sets the diagnostic code.
    #[must_use]
    pub fn with_code(mut self, code: &'static str) -> Self {
        self.code = Some(code);
        self
    }

    /// Sets the file.
    #[must_use]
    pub fn with_file(mut self, file: FileId) -> Self {
        self.file = Some(file);
        self
    }

    /// Sets the source span.
    #[must_use]
    pub fn with_span(mut self, span: Span) -> Self {
        self.span = Some(span);
        self
    }
}

/// Ordered collection of diagnostics.
#[derive(Debug, Default, Clone)]
pub struct DiagnosticBag {
    diagnostics: Vec<Diagnostic>,
}

impl DiagnosticBag {
    /// Creates an empty bag.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Adds a diagnostic.
    pub fn push(&mut self, diagnostic: Diagnostic) {
        self.diagnostics.push(diagnostic);
    }

    /// Adds all diagnostics from another bag.
    pub fn extend(&mut self, other: impl IntoIterator<Item = Diagnostic>) {
        self.diagnostics.extend(other);
    }

    /// Returns the number of diagnostics.
    #[must_use]
    pub fn len(&self) -> usize {
        self.diagnostics.len()
    }

    /// Returns whether the bag is empty.
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.diagnostics.is_empty()
    }

    /// Returns whether the bag contains an error.
    #[must_use]
    pub fn has_errors(&self) -> bool {
        self.diagnostics
            .iter()
            .any(|diagnostic| diagnostic.severity == Severity::Error)
    }

    /// Iterates over diagnostics in insertion order.
    pub fn iter(&self) -> impl Iterator<Item = &Diagnostic> {
        self.diagnostics.iter()
    }

    /// Consumes the bag and returns its diagnostics.
    #[must_use]
    pub fn into_vec(self) -> Vec<Diagnostic> {
        self.diagnostics
    }
}

impl IntoIterator for DiagnosticBag {
    type Item = Diagnostic;
    type IntoIter = std::vec::IntoIter<Diagnostic>;

    fn into_iter(self) -> Self::IntoIter {
        self.diagnostics.into_iter()
    }
}

impl<'a> IntoIterator for &'a DiagnosticBag {
    type Item = &'a Diagnostic;
    type IntoIter = std::slice::Iter<'a, Diagnostic>;

    fn into_iter(self) -> Self::IntoIter {
        self.diagnostics.iter()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn span_line_col_is_one_based() {
        let source = "abc\ndef\n";
        assert_eq!(Span::new(0, 0).line_col(source), (1, 1));
        assert_eq!(Span::new(5, 5).line_col(source), (2, 2));
    }

    #[test]
    fn span_snippet_respects_char_boundaries() {
        let source = "aébc";
        // 0..2 splits the two-byte `é`; the snippet must clamp back to `a`.
        assert_eq!(Span::new(0, 2).snippet(source), "a");
    }

    #[test]
    fn span_merge_covers_both() {
        assert_eq!(Span::new(2, 4).merge(Span::new(1, 3)), Span::new(1, 4));
    }

    #[test]
    fn interner_is_deterministic_and_reuses_symbols() {
        let mut interner = Interner::new();
        let first = interner.intern("hello");
        let second = interner.intern("hello");
        let third = interner.intern("world");
        assert_eq!(first, second);
        assert_ne!(first, third);
        assert_eq!(interner.resolve(first), Some("hello"));
        assert_eq!(interner.resolve(third), Some("world"));
    }

    #[test]
    fn diagnostic_bag_reports_errors() {
        let mut bag = DiagnosticBag::new();
        bag.push(Diagnostic::warning("careful"));
        assert!(!bag.has_errors());
        bag.push(Diagnostic::error("broken").with_code("E0001"));
        assert!(bag.has_errors());
        assert_eq!(bag.len(), 2);
    }

    #[test]
    fn cancellation_token_is_shared_between_clones() {
        let token = CancellationToken::new();
        let clone = token.clone();
        assert!(token.check().is_ok());
        clone.cancel();
        assert!(token.is_cancelled());
        assert_eq!(token.check(), Err(Cancelled));
        token.clear();
        assert!(clone.check().is_ok());
    }
}

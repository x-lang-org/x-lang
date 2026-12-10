//! Lossless X syntax layer — M2.
//!
//! Two layers live here:
//!
//! 1. A **lossless token tree**: every byte of the source belongs either to a
//!    token or to the trivia (whitespace/comments) attached to the token that
//!    follows it. Tokens are grouped by `{}`, `()`, and `[]`; unmatched
//!    delimiters are preserved as error nodes instead of being dropped.
//! 2. An **item index + incremental reparse**: top-level chunks separated by
//!    newlines at delimiter depth zero are tracked as items. Editing one item
//!    re-lexes only that item and its immediate neighbours; untouched items
//!    are reused, so a single-line edit does not reparse the whole file.
//! 3. A **formatter** ([`format_source`]) that normalizes trivia over the same
//!    token tree while preserving every token byte, comment, string, and
//!    interpolation.
//!
//! Grammar productions (declarations, expressions, patterns) are the next
//! layer; they can consume this tree without changing its losslessness or
//! item-reuse contracts.

pub mod format;
pub mod structure;

pub use format::format_source;
pub use structure::{NodeKind, StructuredNode, SyntaxStructure};

use std::fmt;
use std::sync::Arc;

use x_base::Span;
use x_lexer::Lexer;

pub use x_lexer::span::Span as LexSpan;
pub use x_lexer::token::Token;

/// Kind of a lossless syntax node.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SyntaxKind {
    /// The whole file.
    Root,
    /// A `{ ... }` group.
    BraceGroup,
    /// A `( ... )` group.
    ParenGroup,
    /// A `[ ... ]` group.
    BracketGroup,
    /// A delimiter that never matched its partner.
    Error,
}

/// One lexed token together with its surrounding trivia.
#[derive(Clone, Debug, PartialEq)]
pub struct SyntaxToken {
    /// Lexer token kind.
    pub token: Token,
    /// Byte range of `text` in the original source.
    pub span: Span,
    /// Whitespace and comments between the previous token and this one.
    pub leading: Arc<str>,
    /// Exact source text of the token.
    pub text: Arc<str>,
}

/// Child of a [`SyntaxNode`].
#[derive(Clone, Debug, PartialEq)]
pub enum SyntaxElement {
    /// A single token.
    Token(SyntaxToken),
    /// A delimiter group.
    Node(SyntaxNode),
    /// Text the lexer could not tokenize; kept verbatim for losslessness.
    Error(SyntaxError),
}

/// Unlexable source remainder.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SyntaxError {
    /// Rendered lexer error.
    pub message: String,
    /// Byte range in the original source.
    pub span: Span,
    /// Exact source text.
    pub text: Arc<str>,
}

/// A delimiter group or the file root.
#[derive(Clone, Debug, PartialEq)]
pub struct SyntaxNode {
    kind: SyntaxKind,
    children: Vec<SyntaxElement>,
}

impl SyntaxNode {
    /// Returns the node kind.
    #[must_use]
    pub const fn kind(&self) -> SyntaxKind {
        self.kind
    }

    /// Returns the node's children in source order.
    #[must_use]
    pub fn children(&self) -> &[SyntaxElement] {
        &self.children
    }
}

/// Grammar-level category of one top-level item.
///
/// The category comes from the first declaration keyword after attributes and
/// modifiers; it gives tools (outline, folding, incremental invalidation) a
/// stable node kind before the full expression grammar lands.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum ItemKind {
    /// `module ...`
    Module,
    /// `import ...` / `use ...`
    Import,
    /// `function ...`, including `async`/`export`/attribute prefixes.
    Function,
    /// `class ...`
    Class,
    /// `struct ...`
    Struct,
    /// `enum ...`
    Enum,
    /// `trait ...`
    Trait,
    /// `interface ...`
    Interface,
    /// `implement ...`
    Implement,
    /// `type ... = ...`
    TypeAlias,
    /// `newtype ...`
    Newtype,
    /// `record ...`
    Record,
    /// `effect ...`
    Effect,
    /// `let` / `const` / `var` binding.
    Variable,
    /// Any other top-level statement or expression.
    Statement,
    /// The item has no identifiable token (empty/error only).
    Unknown,
}

/// One top-level chunk of the file.
///
/// Items partition the source: `span.start` of an item equals `span.end` of
/// the previous one, and concatenating all items restores the file exactly.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SyntaxItem {
    span: Span,
    kind: ItemKind,
    /// Indices into the tree's root children.
    start: usize,
    end: usize,
}

impl SyntaxItem {
    /// Byte range of the item, including its leading trivia.
    #[must_use]
    pub const fn span(&self) -> Span {
        self.span
    }

    /// Grammar-level category inferred from the item's first keyword.
    #[must_use]
    pub const fn kind(&self) -> ItemKind {
        self.kind
    }
}

/// Statistics from [`SyntaxTree::parse_incremental`].
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct IncrementalStats {
    /// Total bytes in the new source.
    pub total_bytes: usize,
    /// Bytes re-lexed (the changed item plus its immediate neighbours).
    pub reparsed_bytes: usize,
    /// Items copied from the previous tree.
    pub reused_items: usize,
    /// Items produced by the re-lexed region.
    pub reparsed_items: usize,
}

impl IncrementalStats {
    /// Returns the share of the file that was re-lexed, in percent.
    #[must_use]
    pub fn reparsed_percent(&self) -> f64 {
        if self.total_bytes == 0 {
            0.0
        } else {
            (self.reparsed_bytes as f64 / self.total_bytes as f64) * 100.0
        }
    }
}

/// Lossless syntax tree for one file.
#[derive(Clone, Debug)]
pub struct SyntaxTree {
    source: Arc<str>,
    root: SyntaxNode,
    items: Vec<SyntaxItem>,
}

impl SyntaxTree {
    /// Lexes `source` and builds the lossless token tree.
    ///
    /// Lexing never fails the whole tree: the first unlexable remainder is
    /// stored as [`SyntaxError`] so diagnostics and formatting keep working.
    #[must_use]
    pub fn parse(source: impl Into<Arc<str>>) -> Self {
        let source = source.into();
        let (tokens, error) = lex(&source, 0);
        let mut root_children = Vec::new();
        let mut items = Vec::new();

        for (span, kind, elements) in build_items(&tokens) {
            let start = root_children.len();
            root_children.extend(elements);
            items.push(SyntaxItem {
                span,
                kind,
                start,
                end: root_children.len(),
            });
        }

        if let Some(error) = error {
            let start = root_children.len();
            root_children.push(SyntaxElement::Error(error));
            if let Some(last) = items.last_mut() {
                last.end = root_children.len();
                last.span.end = source.len();
            } else {
                items.push(SyntaxItem {
                    span: Span::new(0, source.len()),
                    kind: ItemKind::Unknown,
                    start,
                    end: root_children.len(),
                });
            }
        }

        Self {
            root: SyntaxNode {
                kind: SyntaxKind::Root,
                children: root_children,
            },
            source,
            items,
        }
    }

    /// Reparses only the items touched by an edit.
    ///
    /// The changed region is expanded to item boundaries plus one neighbour on
    /// each side. The neighbours matter: deleting trivia between two items can
    /// merge their tokens, and the merge point must be lexed as part of one
    /// region to match a full parse. Trees containing a lexer error fall back
    /// to a full parse.
    #[must_use]
    pub fn parse_incremental(old: &Self, source: impl Into<Arc<str>>) -> (Self, IncrementalStats) {
        let source = source.into();
        let total_bytes = source.len();

        if old.has_error() || old.items.is_empty() {
            let tree = Self::parse(Arc::clone(&source));
            let stats = IncrementalStats {
                total_bytes,
                reparsed_bytes: total_bytes,
                reused_items: 0,
                reparsed_items: tree.items.len(),
            };
            return (tree, stats);
        }

        if old.source.as_ref() == source.as_ref() {
            return (
                old.clone(),
                IncrementalStats {
                    total_bytes,
                    reparsed_bytes: 0,
                    reused_items: old.items.len(),
                    reparsed_items: 0,
                },
            );
        }

        let (prefix, old_edit_end) = common_edit_range(&old.source, &source);

        // First item whose end is after the unchanged prefix; the edit starts
        // inside this item (or in the trivia it owns).
        let changed_first = old.items.partition_point(|item| item.span.end <= prefix);
        // First item that starts at or after the old edit end. A pure
        // insertion replaces no old items, so its right boundary is the item
        // containing the insertion point.
        let changed_end = if old_edit_end == prefix {
            changed_first
        } else {
            old.items
                .partition_point(|item| item.span.start < old_edit_end)
        };
        let mut region_first = changed_first.saturating_sub(1);
        let mut region_end = changed_end
            .max(changed_first)
            .saturating_add(1)
            .min(old.items.len());
        if region_first >= region_end {
            region_first = changed_first.min(old.items.len());
            region_end = region_first;
        }

        let region_start = if region_first < old.items.len() {
            old.items[region_first].span.start
        } else {
            old.source.len()
        };
        let region_old_end = if region_end > 0 {
            old.items[region_end - 1].span.end
        } else {
            0
        };
        // Text after `region_old_end` is unchanged and sits at the end of the
        // new source, so map the boundary through the suffix length.
        let suffix_len = old.source.len().saturating_sub(region_old_end);
        let region_end_new = source.len().saturating_sub(suffix_len);
        let region_end_new = region_end_new.max(region_start).min(source.len());

        let mut root_children = Vec::new();
        let mut items = Vec::new();

        for item in &old.items[..region_first] {
            let start = root_children.len();
            root_children.extend(old.slice_item(item).iter().cloned());
            items.push(SyntaxItem {
                span: item.span,
                kind: item.kind,
                start,
                end: root_children.len(),
            });
        }

        let region_text = source.get(region_start..region_end_new).unwrap_or_default();
        let (mut tokens, error) = lex(region_text, region_start);
        if error.is_some() {
            // A new lexer error invalidates the item assumptions; rebuild the
            // whole file so the error node covers the real remainder.
            let tree = Self::parse(Arc::clone(&source));
            let stats = IncrementalStats {
                total_bytes,
                reparsed_bytes: total_bytes,
                reused_items: 0,
                reparsed_items: tree.items.len(),
            };
            return (tree, stats);
        }
        // An Eof token is meaningful only when the region reaches the end of
        // the file; otherwise it is an artifact of lexing a sub-slice and must
        // not appear between reused items.
        if region_end_new < source.len()
            && tokens
                .last()
                .is_some_and(|token| matches!(token.token, Token::Eof))
        {
            tokens.pop();
        }
        let mut reparsed_items = 0;
        for (span, kind, elements) in build_items(&tokens) {
            let start = root_children.len();
            root_children.extend(elements);
            items.push(SyntaxItem {
                span,
                kind,
                start,
                end: root_children.len(),
            });
            reparsed_items += 1;
        }

        let mut reused_items = items.len();
        for item in &old.items[region_end..] {
            let start = root_children.len();
            for element in old.slice_item(item) {
                root_children.push(shift_element(element, old.source.len(), source.len()));
            }
            items.push(SyntaxItem {
                span: shift_span(item.span, old.source.len(), source.len()),
                kind: item.kind,
                start,
                end: root_children.len(),
            });
            reused_items += 1;
        }

        let tree = Self {
            root: SyntaxNode {
                kind: SyntaxKind::Root,
                children: root_children,
            },
            source,
            items,
        };
        let stats = IncrementalStats {
            total_bytes,
            reparsed_bytes: region_end_new.saturating_sub(region_start),
            reused_items,
            reparsed_items,
        };
        (tree, stats)
    }

    fn slice_item(&self, item: &SyntaxItem) -> &[SyntaxElement] {
        &self.root.children[item.start..item.end]
    }

    fn has_error(&self) -> bool {
        fn element_has_error(element: &SyntaxElement) -> bool {
            match element {
                SyntaxElement::Error(_) => true,
                SyntaxElement::Node(node) => node.children.iter().any(element_has_error),
                SyntaxElement::Token(_) => false,
            }
        }
        self.root.children.iter().any(element_has_error)
    }

    /// Returns the original source text.
    #[must_use]
    pub fn source(&self) -> &str {
        &self.source
    }

    /// Returns the file root node.
    #[must_use]
    pub const fn root(&self) -> &SyntaxNode {
        &self.root
    }

    /// Returns the top-level items in source order.
    #[must_use]
    pub fn items(&self) -> &[SyntaxItem] {
        &self.items
    }

    /// Collects every token in source order.
    ///
    /// The returned references stay valid for the lifetime of the tree; tools
    /// that need a stable symbol index can clone the token data they keep.
    #[must_use]
    pub fn tokens(&self) -> Vec<&SyntaxToken> {
        fn collect<'a>(node: &'a SyntaxNode, out: &mut Vec<&'a SyntaxToken>) {
            for child in &node.children {
                match child {
                    SyntaxElement::Token(token) => out.push(token),
                    SyntaxElement::Node(node) => collect(node, out),
                    SyntaxElement::Error(_) => {}
                }
            }
        }
        let mut out = Vec::new();
        collect(&self.root, &mut out);
        out
    }

    /// Reconstructs the source byte for byte.
    #[must_use]
    pub fn to_source(&self) -> String {
        let mut out = String::with_capacity(self.source.len());
        write_node(&self.root, &mut out);
        out
    }

    /// Renders an indented tree for `--emit cst` and tests.
    #[must_use]
    pub fn dump(&self) -> String {
        let mut out = String::new();
        dump_node(&self.root, 0, &mut out);
        out
    }
}

impl fmt::Display for SyntaxTree {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.dump())
    }
}

fn lex(source: &str, base: usize) -> (Vec<SyntaxToken>, Option<SyntaxError>) {
    let mut tokens = Vec::new();
    let mut offset = 0;
    let mut lexer = Lexer::new(source);
    loop {
        match lexer.next_token() {
            Ok((token, span)) => {
                let span = Span::new(
                    base + span.start.min(source.len()),
                    base + span.end.min(source.len()),
                );
                let leading = source
                    .get(offset..span.start.saturating_sub(base))
                    .unwrap_or("");
                let text = source
                    .get(span.start.saturating_sub(base)..span.end.saturating_sub(base))
                    .unwrap_or("");
                let is_eof = matches!(token, Token::Eof);
                tokens.push(SyntaxToken {
                    token,
                    span,
                    leading: Arc::from(leading),
                    text: Arc::from(text),
                });
                offset = span.end.saturating_sub(base);
                if is_eof {
                    break;
                }
            }
            Err(lex_error) => {
                let text = source.get(offset..).unwrap_or("");
                return (
                    tokens,
                    Some(SyntaxError {
                        message: lex_error.to_string(),
                        span: Span::new(base + offset, base + source.len()),
                        text: Arc::from(text),
                    }),
                );
            }
        }
    }
    (tokens, None)
}

fn build_items(tokens: &[SyntaxToken]) -> Vec<(Span, ItemKind, Vec<SyntaxElement>)> {
    let ranges = split_item_ranges(tokens);
    let mut items = Vec::with_capacity(ranges.len());
    for (start, end) in ranges {
        let first = &tokens[start];
        let last = &tokens[end - 1];
        let span = Span::new(
            first.span.start.saturating_sub(first.leading.len()),
            last.span.end,
        );
        let node = build_tree(tokens[start..end].to_vec());
        let kind = item_kind(&node.children);
        items.push((span, kind, node.children));
    }
    items
}

/// Infers the grammar-level item category from the first significant token.
///
/// Attributes (`@name`, `@name(...)`) and declaration modifiers are skipped.
/// Anything that does not start with a declaration keyword is a top-level
/// statement, which is legal in X scripts.
fn item_kind(elements: &[SyntaxElement]) -> ItemKind {
    let mut index = 0;
    let mut saw_token = false;
    while index < elements.len() {
        let SyntaxElement::Token(token) = &elements[index] else {
            index += 1;
            continue;
        };
        saw_token = true;

        if matches!(token.token, Token::AtSign) {
            index += 1;
            // `@name`, `@name.path`, and `@name(...)` decorate the next item.
            while let Some(SyntaxElement::Token(next)) = elements.get(index) {
                if matches!(next.token, Token::Ident(_)) || matches!(next.token, Token::Dot) {
                    index += 1;
                } else {
                    break;
                }
            }
            if matches!(elements.get(index), Some(SyntaxElement::Node(_))) {
                index += 1;
            }
            continue;
        }

        match token.token {
            Token::Public
            | Token::Private
            | Token::Protected
            | Token::Internal
            | Token::Abstract
            | Token::Virtual
            | Token::Override
            | Token::Final
            | Token::Static
            | Token::Async
            | Token::Extern
            | Token::Unsafe
            | Token::Export => {
                index += 1;
                continue;
            }
            Token::Module => return ItemKind::Module,
            Token::Import | Token::Use => return ItemKind::Import,
            Token::Function => return ItemKind::Function,
            Token::Class => return ItemKind::Class,
            Token::Struct => return ItemKind::Struct,
            Token::Enum => return ItemKind::Enum,
            Token::Trait => return ItemKind::Trait,
            Token::Interface => return ItemKind::Interface,
            Token::Implement => return ItemKind::Implement,
            Token::Type => return ItemKind::TypeAlias,
            Token::Newtype => return ItemKind::Newtype,
            Token::Record => return ItemKind::Record,
            Token::Effect => return ItemKind::Effect,
            Token::Let | Token::Val | Token::Var | Token::Const | Token::Constant => {
                return ItemKind::Variable;
            }
            _ => return ItemKind::Statement,
        }
    }
    if saw_token {
        ItemKind::Statement
    } else {
        ItemKind::Unknown
    }
}

/// Splits the token stream into top-level items.
///
/// A boundary is placed after a token when delimiter depth is zero and the
/// next token starts on a new line (or after a top-level semicolon). A line
/// that only carries attributes (`@inline`) stays attached to the declaration
/// it decorates. Trailing trivia is kept in the last real item rather than
/// becoming an EOF-only item.
fn split_item_ranges(tokens: &[SyntaxToken]) -> Vec<(usize, usize)> {
    if tokens.is_empty() {
        return Vec::new();
    }
    let mut ranges = Vec::new();
    let mut depth = 0usize;
    let mut item_start = 0usize;
    for index in 0..tokens.len() {
        let token = &tokens[index].token;
        if opening_group(token).is_some() {
            depth += 1;
        } else if closing_group(token).is_some() {
            depth = depth.saturating_sub(1);
        }

        let next = tokens.get(index + 1);
        let next_is_eof = next.is_some_and(|token| matches!(token.token, Token::Eof));
        let newline_follows = next.is_some_and(|token| token.leading.contains('\n'));
        let decorator_pending = matches!(tokens[item_start].token, Token::AtSign)
            && !tokens[item_start..=index]
                .iter()
                .any(|token| is_item_keyword(&token.token));
        let split_here = depth == 0
            && next.is_some()
            && !next_is_eof
            && (matches!(token, Token::Semicolon) || (newline_follows && !decorator_pending));
        if split_here {
            ranges.push((item_start, index + 1));
            item_start = index + 1;
        }
    }
    if item_start < tokens.len() {
        ranges.push((item_start, tokens.len()));
    }
    ranges
}

fn is_item_keyword(token: &Token) -> bool {
    matches!(
        token,
        Token::Module
            | Token::Import
            | Token::Use
            | Token::Function
            | Token::Class
            | Token::Struct
            | Token::Enum
            | Token::Trait
            | Token::Interface
            | Token::Implement
            | Token::Type
            | Token::Newtype
            | Token::Record
            | Token::Effect
            | Token::Let
            | Token::Val
            | Token::Var
            | Token::Const
            | Token::Constant
    )
}

fn common_edit_range(old: &str, new: &str) -> (usize, usize) {
    let mut prefix = 0;
    for (old_char, new_char) in old.chars().zip(new.chars()) {
        if old_char != new_char {
            break;
        }
        prefix += old_char.len_utf8();
    }

    let old_rest = &old[prefix..];
    let new_rest = &new[prefix..];
    let mut suffix = 0;
    for (old_char, new_char) in old_rest.chars().rev().zip(new_rest.chars().rev()) {
        if old_char != new_char {
            break;
        }
        suffix += old_char.len_utf8();
    }
    (prefix, old.len().saturating_sub(suffix))
}

fn write_node(node: &SyntaxNode, out: &mut String) {
    for child in &node.children {
        match child {
            SyntaxElement::Token(token) => {
                out.push_str(&token.leading);
                out.push_str(&token.text);
            }
            SyntaxElement::Node(node) => write_node(node, out),
            SyntaxElement::Error(error) => out.push_str(&error.text),
        }
    }
}

fn dump_node(node: &SyntaxNode, depth: usize, out: &mut String) {
    let indent = "  ".repeat(depth);
    out.push_str(&indent);
    out.push_str(&format!("{:?}\n", node.kind));
    for child in &node.children {
        match child {
            SyntaxElement::Token(token) => {
                out.push_str(&"  ".repeat(depth + 1));
                out.push_str(&format!(
                    "{:?} {:?} @{}..{}\n",
                    token.token, token.text, token.span.start, token.span.end
                ));
            }
            SyntaxElement::Node(node) => dump_node(node, depth + 1, out),
            SyntaxElement::Error(error) => {
                out.push_str(&"  ".repeat(depth + 1));
                out.push_str(&format!(
                    "Error {:?} @{}..{}\n",
                    error.message, error.span.start, error.span.end
                ));
            }
        }
    }
}

fn opening_group(token: &Token) -> Option<SyntaxKind> {
    match token {
        Token::LeftBrace => Some(SyntaxKind::BraceGroup),
        Token::LeftParen => Some(SyntaxKind::ParenGroup),
        Token::LeftBracket => Some(SyntaxKind::BracketGroup),
        _ => None,
    }
}

fn closing_group(token: &Token) -> Option<SyntaxKind> {
    match token {
        Token::RightBrace => Some(SyntaxKind::BraceGroup),
        Token::RightParen => Some(SyntaxKind::ParenGroup),
        Token::RightBracket => Some(SyntaxKind::BracketGroup),
        _ => None,
    }
}

fn build_tree(tokens: Vec<SyntaxToken>) -> SyntaxNode {
    let mut stack: Vec<(SyntaxKind, Vec<SyntaxElement>)> = vec![(SyntaxKind::Root, Vec::new())];

    for token in tokens {
        if let Some(group) = opening_group(&token.token) {
            stack.push((group, vec![SyntaxElement::Token(token)]));
            continue;
        }

        if let Some(group) = closing_group(&token.token) {
            // Close the nearest matching group. Unmatched frames in between are
            // preserved as error nodes instead of being discarded.
            let matching = stack
                .iter()
                .rposition(|(kind, _)| *kind == group && *kind != SyntaxKind::Root);
            match matching {
                Some(index) => {
                    while stack.len() > index + 1 {
                        close_frame(&mut stack, SyntaxKind::Error);
                    }
                    let (kind, mut children) =
                        stack.pop().unwrap_or((SyntaxKind::Error, Vec::new()));
                    children.push(SyntaxElement::Token(token));
                    let node = SyntaxNode { kind, children };
                    if let Some((_, parent)) = stack.last_mut() {
                        parent.push(SyntaxElement::Node(node));
                    }
                }
                None => {
                    // A stray closing delimiter stays as a token at this level.
                    if let Some((_, children)) = stack.last_mut() {
                        children.push(SyntaxElement::Token(token));
                    }
                }
            }
            continue;
        }

        if let Some((_, children)) = stack.last_mut() {
            children.push(SyntaxElement::Token(token));
        }
    }

    while stack.len() > 1 {
        close_frame(&mut stack, SyntaxKind::Error);
    }

    let (kind, children) = stack.pop().unwrap_or((SyntaxKind::Root, Vec::new()));
    SyntaxNode { kind, children }
}

fn close_frame(stack: &mut Vec<(SyntaxKind, Vec<SyntaxElement>)>, kind: SyntaxKind) {
    let (_, children) = stack.pop().unwrap_or((SyntaxKind::Error, Vec::new()));
    // An unclosed group keeps its opening delimiter but is reported as an
    // error node so later grammar passes can see the recovery point.
    let node = SyntaxNode { kind, children };
    if let Some((_, parent)) = stack.last_mut() {
        parent.push(SyntaxElement::Node(node));
    }
}

/// Maps a span that sits after an edit by preserving its distance to the end.
fn shift_span(span: Span, old_len: usize, new_len: usize) -> Span {
    Span::new(
        shift_offset(span.start, old_len, new_len),
        shift_offset(span.end, old_len, new_len),
    )
}

fn shift_offset(offset: usize, old_len: usize, new_len: usize) -> usize {
    new_len.saturating_sub(old_len.saturating_sub(offset))
}

fn shift_element(element: &SyntaxElement, old_len: usize, new_len: usize) -> SyntaxElement {
    match element {
        SyntaxElement::Token(token) => {
            let mut token = token.clone();
            token.span = shift_span(token.span, old_len, new_len);
            SyntaxElement::Token(token)
        }
        SyntaxElement::Node(node) => SyntaxElement::Node(SyntaxNode {
            kind: node.kind,
            children: node
                .children
                .iter()
                .map(|child| shift_element(child, old_len, new_len))
                .collect(),
        }),
        SyntaxElement::Error(error) => {
            let mut error = error.clone();
            error.span = shift_span(error.span, old_len, new_len);
            SyntaxElement::Error(error)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const RICH: &str = r#"// header comment
module demo;

/* block
   comment */
export function add(a: integer, b: integer) -> integer {
    let pairs = [(1, 2), (3, 4)];
    "sum: ${a + b}"
    a + b
}
"#;

    #[test]
    fn roundtrips_byte_for_byte() {
        let tree = SyntaxTree::parse(RICH);
        assert_eq!(tree.to_source(), RICH);
        assert_eq!(tree.source(), RICH);
    }

    #[test]
    fn preserves_comments_as_leading_trivia() {
        let tree = SyntaxTree::parse(RICH);
        let dump = tree.dump();
        assert!(dump.contains("BraceGroup"), "{dump}");
        assert!(dump.contains("ParenGroup"), "{dump}");
        assert!(dump.contains("BracketGroup"), "{dump}");
        assert!(dump.contains("LeftBrace"), "{dump}");

        let first_token = match &tree.root().children()[0] {
            SyntaxElement::Token(token) => token,
            other => panic!("expected first token, got {other:?}"),
        };
        assert!(first_token.leading.contains("// header comment"));
    }

    #[test]
    fn items_partition_the_source() {
        let tree = SyntaxTree::parse(RICH);
        let items = tree.items();
        assert!(items.len() >= 2, "expected several items, got {items:?}");
        assert_eq!(items[0].span().start, 0);
        assert_eq!(items[items.len() - 1].span().end, RICH.len());
        for pair in items.windows(2) {
            assert_eq!(pair[0].span().end, pair[1].span().start);
        }
    }

    #[test]
    fn classifies_top_level_items() {
        let source = concat!(
            "// leading comment\n",
            "module demo;\n",
            "@inline\n",
            "export async function run() -> integer { 1 }\n",
            "let answer = 42\n",
            "class Box {}\n",
            "import std.types\n",
            "implement Display for Box {}\n",
            "type Name = string\n",
            "println(answer)\n",
        );
        let tree = SyntaxTree::parse(source);
        let kinds: Vec<ItemKind> = tree.items().iter().map(SyntaxItem::kind).collect();
        assert_eq!(
            kinds,
            vec![
                ItemKind::Module,
                ItemKind::Function,
                ItemKind::Variable,
                ItemKind::Class,
                ItemKind::Import,
                ItemKind::Implement,
                ItemKind::TypeAlias,
                ItemKind::Statement,
            ],
            "{}",
            tree.dump()
        );
        assert_eq!(tree.to_source(), source);
    }

    #[test]
    fn decorated_item_stays_one_item() {
        let source = "@cached\n@inline\nexport function run() -> integer { 1 }\n";
        let tree = SyntaxTree::parse(source);
        assert_eq!(tree.items().len(), 1);
        assert_eq!(tree.items()[0].kind(), ItemKind::Function);
        assert_eq!(tree.items()[0].span().start, 0);
        assert_eq!(tree.to_source(), source);
    }

    #[test]
    fn rich_document_item_kinds() {
        let tree = SyntaxTree::parse(RICH);
        assert_eq!(tree.items()[0].kind(), ItemKind::Module);
        assert_eq!(tree.items()[1].kind(), ItemKind::Function);
    }

    #[test]
    fn incremental_no_change_reuses_everything() {
        let tree = SyntaxTree::parse(RICH);
        let (updated, stats) = SyntaxTree::parse_incremental(&tree, RICH);
        assert_eq!(updated.to_source(), RICH);
        assert_eq!(stats.reparsed_bytes, 0);
        assert_eq!(stats.reused_items, tree.items().len());
    }

    #[test]
    fn incremental_matches_full_parse_after_single_line_edit() {
        let tree = SyntaxTree::parse(RICH);
        let edited = RICH.replace("a + b", "a + b + 1");
        let (updated, stats) = SyntaxTree::parse_incremental(&tree, edited.as_str());
        let full = SyntaxTree::parse(edited.as_str());

        assert_eq!(updated.to_source(), edited);
        assert_eq!(updated.dump(), full.dump());
        assert!(stats.reparsed_bytes <= edited.len());
    }

    #[test]
    fn incremental_handles_insertions_and_deletions() {
        let source = "let a = 1\nlet b = 2\nlet c = 3\n";
        let tree = SyntaxTree::parse(source);

        let inserted = "let a = 1\nlet extra = 9\nlet b = 2\nlet c = 3\n";
        let (updated, stats) = SyntaxTree::parse_incremental(&tree, inserted);
        assert_eq!(updated.to_source(), inserted);
        assert_eq!(updated.dump(), SyntaxTree::parse(inserted).dump());
        assert!(stats.reparsed_bytes < inserted.len());

        let deleted = "let a = 1\nlet c = 3\n";
        let (updated, stats) = SyntaxTree::parse_incremental(&tree, deleted);
        assert_eq!(updated.to_source(), deleted);
        assert_eq!(updated.dump(), SyntaxTree::parse(deleted).dump());
        assert!(stats.reparsed_bytes < source.len());
    }

    #[test]
    fn incremental_single_line_edit_stays_under_ten_percent() {
        let mut source = String::new();
        for index in 0..200 {
            source.push_str(&format!("function f{index}() -> integer {{ {index} }}\n"));
        }
        let tree = SyntaxTree::parse(source.as_str());

        let edited = source.replace(
            "function f100() -> integer { 100 }",
            "function f100() -> integer { 101 }",
        );
        let (updated, stats) = SyntaxTree::parse_incremental(&tree, edited.as_str());

        assert_eq!(updated.to_source(), edited);
        assert_eq!(updated.dump(), SyntaxTree::parse(edited.as_str()).dump());
        assert!(
            stats.reparsed_percent() < 10.0,
            "reparsed {:.2}% ({} of {} bytes)",
            stats.reparsed_percent(),
            stats.reparsed_bytes,
            stats.total_bytes
        );
    }

    #[test]
    fn recovers_from_unclosed_groups() {
        let source = "function f() {\n    let x = [1, 2\n";
        let tree = SyntaxTree::parse(source);
        assert_eq!(tree.to_source(), source);
        assert!(tree.dump().contains("Error"), "{}", tree.dump());
    }

    #[test]
    fn stray_closing_delimiter_is_preserved() {
        let source = "let x = 1 }\nlet y = 2\n";
        let tree = SyntaxTree::parse(source);
        assert_eq!(tree.to_source(), source);
    }

    #[test]
    fn lexer_error_keeps_remaining_source() {
        let source = "let s = \"unterminated\n";
        let tree = SyntaxTree::parse(source);
        assert_eq!(tree.to_source(), source);
        let dump = tree.dump();
        assert!(dump.contains("Error"), "{dump}");
    }

    #[test]
    fn empty_source_roundtrips() {
        let tree = SyntaxTree::parse("");
        assert_eq!(tree.to_source(), "");
        assert_eq!(tree.root().kind(), SyntaxKind::Root);
    }
}

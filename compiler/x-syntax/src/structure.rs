//! Grammar-level structure over the lossless token tree.
//!
//! The token tree in [`crate::SyntaxTree`] groups delimiters and preserves
//! every byte, but it does not know where a declaration, statement, or
//! expression starts. This module adds that layer without re-lexing and
//! without discarding trivia: it derives a tree of node ranges (declaration →
//! parameters/body → statements → expressions) from tokens and delimiter
//! nesting.
//!
//! The derivation is intentionally structural rather than semantic. It never
//! rejects input: unterminated groups, stray delimiters, and foreign syntax
//! simply produce fewer or coarser nodes, while the token tree remains the
//! lossless authority. Tooling that needs exact grammar (the type checker)
//! keeps using `x-parser`; tools that need "what construct is at this offset"
//! (formatter, outline, folding, highlighting, quick fixes) can use this
//! structure.
//!
//! Invariants, checked by tests over every repository example:
//!
//! - node ranges nest (a child is entirely inside its parent),
//! - siblings do not overlap and are in source order,
//! - every root covers exactly one top-level item,
//! - concatenating roots' token ranges covers every non-EOF token.

use x_base::Span;

use crate::{ItemKind, SyntaxToken, SyntaxTree, Token};

/// Grammar-level kind of a [`StructuredNode`].
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum NodeKind {
    /// `module ...`
    Module,
    /// `import ...` / `use ...`
    Import,
    /// Function declaration or method.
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
    /// `type Name = ...`
    TypeAlias,
    /// `newtype ...`
    Newtype,
    /// `record ...`
    Record,
    /// `effect ...`
    Effect,
    /// A top-level binding.
    Variable,
    /// A top-level statement/expression item.
    TopLevelStatement,
    /// A `{ ... }` body or control-flow block.
    Block,
    /// A `( ... )` parameter list in a declaration.
    ParameterList,
    /// One parameter inside a [`NodeKind::ParameterList`].
    Parameter,
    /// A statement inside a block.
    Statement,
    /// A `let`/`val`/`var`/`const` binding.
    LetStatement,
    /// A `return ...` statement.
    ReturnStatement,
    /// An `if ...` statement.
    IfStatement,
    /// A `while ...` statement.
    WhileStatement,
    /// A `for ...` statement.
    ForStatement,
    /// A `loop ...` statement.
    LoopStatement,
    /// A `match ...` statement.
    MatchStatement,
    /// An assignment statement.
    AssignmentStatement,
    /// A statement that is just an expression.
    ExpressionStatement,
    /// An expression region.
    Expression,
    /// An expression with a binary operator.
    BinaryExpression,
    /// An expression with a prefix operator.
    UnaryExpression,
    /// A call `callee(args)`.
    CallExpression,
    /// An index `base[index]`.
    IndexExpression,
    /// A field access `base.field`.
    FieldExpression,
    /// A literal expression.
    Literal,
    /// A name or path expression.
    Identifier,
    /// A region the structural pass could not classify further.
    Raw,
}

/// One grammar-level node range.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct StructuredNode {
    kind: NodeKind,
    span: Span,
    first_token: usize,
    end_token: usize,
    children: Vec<StructuredNode>,
}

impl StructuredNode {
    /// Node category.
    #[must_use]
    pub const fn kind(&self) -> NodeKind {
        self.kind
    }

    /// Byte range covering the node's tokens (trivia excluded).
    #[must_use]
    pub const fn span(&self) -> Span {
        self.span
    }

    /// First token index in the flat token list.
    #[must_use]
    pub const fn first_token(&self) -> usize {
        self.first_token
    }

    /// One past the last token index.
    #[must_use]
    pub const fn end_token(&self) -> usize {
        self.end_token
    }

    /// Child nodes in source order.
    #[must_use]
    pub fn children(&self) -> &[StructuredNode] {
        &self.children
    }

    /// Visits this node and its descendants in pre-order.
    pub fn walk<'a>(&'a self, visitor: &mut impl FnMut(&'a StructuredNode)) {
        visitor(self);
        for child in &self.children {
            child.walk(visitor);
        }
    }
}

/// The grammar structure of one file.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SyntaxStructure {
    roots: Vec<StructuredNode>,
    token_count: usize,
}

impl SyntaxTree {
    /// Builds the grammar-level structure over this tree.
    #[must_use]
    pub fn structure(&self) -> SyntaxStructure {
        SyntaxStructure::build(self)
    }
}

impl SyntaxStructure {
    /// Builds the structure from a lossless tree.
    #[must_use]
    pub fn build(tree: &SyntaxTree) -> Self {
        let tokens = tree.tokens();
        let token_count = tokens.len();
        let mut roots = Vec::new();
        for item in tree.items() {
            let mut start = 0;
            while start < tokens.len() && tokens[start].span.end <= item.span().start {
                start += 1;
            }
            let mut end = start;
            while end < tokens.len()
                && tokens[end].span.end <= item.span().end
                && !matches!(tokens[end].token, Token::Eof)
            {
                end += 1;
            }
            if start >= end {
                continue;
            }
            let builder = Builder {
                tokens: &tokens,
                item_kind: item.kind(),
            };
            roots.push(builder.build_item(start, end));
        }
        Self { roots, token_count }
    }

    /// Root nodes, one per top-level item.
    #[must_use]
    pub fn roots(&self) -> &[StructuredNode] {
        &self.roots
    }

    /// Number of tokens in the underlying tree.
    #[must_use]
    pub const fn token_count(&self) -> usize {
        self.token_count
    }

    /// Visits every node in pre-order.
    pub fn walk<'a>(&'a self, visitor: &mut impl FnMut(&'a StructuredNode)) {
        for root in &self.roots {
            root.walk(visitor);
        }
    }

    /// Returns the deepest node containing `offset`.
    #[must_use]
    pub fn node_at(&self, offset: usize) -> Option<&StructuredNode> {
        fn find(nodes: &[StructuredNode], offset: usize) -> Option<&StructuredNode> {
            for node in nodes {
                if offset < node.span.start || offset >= node.span.end {
                    continue;
                }
                if let Some(child) = find(&node.children, offset) {
                    return Some(child);
                }
                return Some(node);
            }
            None
        }
        find(&self.roots, offset)
    }

    /// Renders an indented tree for debugging and `--emit cst`.
    #[must_use]
    pub fn dump(&self) -> String {
        let mut out = String::new();
        for root in &self.roots {
            dump_node(root, 0, &mut out);
        }
        out
    }
}

fn dump_node(node: &StructuredNode, depth: usize, out: &mut String) {
    out.push_str(&"  ".repeat(depth));
    out.push_str(&format!(
        "{:?} @{}..{}\n",
        node.kind, node.span.start, node.span.end
    ));
    for child in &node.children {
        dump_node(child, depth + 1, out);
    }
}

struct Builder<'a> {
    tokens: &'a [&'a SyntaxToken],
    item_kind: ItemKind,
}

impl<'a> Builder<'a> {
    fn token(&self, index: usize) -> Option<&'a SyntaxToken> {
        self.tokens.get(index).copied()
    }

    fn token_kind(&self, index: usize) -> Option<&'a Token> {
        self.token(index).map(|token| &token.token)
    }

    fn span(&self, start: usize, end: usize) -> Span {
        if start >= end {
            let offset = self.token(start).map_or(0, |token| token.span.start);
            return Span::new(offset, offset);
        }
        let first = self.token(start).map_or(0, |token| token.span.start);
        let last = self
            .token(end.saturating_sub(1))
            .map_or(first, |token| token.span.end);
        Span::new(first, last)
    }

    fn make(
        &self,
        kind: NodeKind,
        start: usize,
        end: usize,
        children: Vec<StructuredNode>,
    ) -> StructuredNode {
        StructuredNode {
            kind,
            span: self.span(start, end),
            first_token: start,
            end_token: end,
            children,
        }
    }

    fn build_item(&self, start: usize, end: usize) -> StructuredNode {
        let kind = item_node_kind(self.item_kind);
        match self.item_kind {
            ItemKind::Function => self.build_function(start, end, kind),
            ItemKind::Class
            | ItemKind::Struct
            | ItemKind::Trait
            | ItemKind::Interface
            | ItemKind::Implement
            | ItemKind::Enum
            | ItemKind::Record
            | ItemKind::Effect => self.build_container(start, end, kind),
            ItemKind::Variable => self.build_statement(start, end),
            ItemKind::Statement => self.build_statement(start, end),
            ItemKind::Module
            | ItemKind::Import
            | ItemKind::TypeAlias
            | ItemKind::Newtype
            | ItemKind::Unknown => self.make(kind, start, end, Vec::new()),
        }
    }

    fn build_function(&self, start: usize, end: usize, kind: NodeKind) -> StructuredNode {
        let mut children = Vec::new();
        let mut cursor = start;
        while cursor < end {
            match self.token_kind(cursor) {
                Some(Token::LeftParen) => {
                    if let Some(close) = self.matching_close(cursor, end) {
                        children.push(self.build_parameters(cursor, close + 1));
                        cursor = close + 1;
                        continue;
                    }
                }
                Some(Token::LeftBrace) => {
                    if let Some(close) = self.matching_close(cursor, end) {
                        children.push(self.build_block(cursor, close + 1));
                        cursor = close + 1;
                        continue;
                    }
                }
                _ => {}
            }
            cursor += 1;
        }
        self.make(kind, start, end, children)
    }

    /// Container declarations (class/struct/trait/implement/...) keep their
    /// header raw and treat the first top-level brace group as a member block.
    fn build_container(&self, start: usize, end: usize, kind: NodeKind) -> StructuredNode {
        let mut children = Vec::new();
        let mut depth = 0usize;
        let mut index = start;
        while index < end {
            let Some(token) = self.token_kind(index) else {
                break;
            };
            match token {
                Token::LeftBrace if depth == 0 => {
                    if let Some(close) = self.matching_close(index, end) {
                        children.push(self.build_block(index, close + 1));
                        index = close + 1;
                        continue;
                    }
                }
                Token::LeftParen | Token::LeftBracket | Token::LeftBrace => depth += 1,
                Token::RightParen | Token::RightBracket | Token::RightBrace => {
                    depth = depth.saturating_sub(1);
                }
                _ => {}
            }
            index += 1;
        }
        self.make(kind, start, end, children)
    }

    fn build_parameters(&self, start: usize, end: usize) -> StructuredNode {
        let inner_start = (start + 1).min(end);
        let inner_end = end.saturating_sub(1).max(inner_start);
        let mut children = Vec::new();
        for (parameter_start, parameter_end) in
            split_top_level(self.tokens, inner_start, inner_end, Token::Comma)
        {
            if parameter_start < parameter_end {
                children.push(self.make(
                    NodeKind::Parameter,
                    parameter_start,
                    parameter_end,
                    Vec::new(),
                ));
            }
        }
        self.make(NodeKind::ParameterList, start, end, children)
    }

    fn build_block(&self, open: usize, end: usize) -> StructuredNode {
        let inner_start = (open + 1).min(end);
        let inner_end = end.saturating_sub(1).max(inner_start);
        let mut children = Vec::new();
        for (statement_start, statement_end) in
            statement_ranges(self.tokens, inner_start, inner_end)
        {
            let node = self.build_statement(statement_start, statement_end);
            if node.end_token > node.first_token {
                children.push(node);
            }
        }
        self.make(NodeKind::Block, open, end, children)
    }

    fn build_statement(&self, start: usize, end: usize) -> StructuredNode {
        let mut start = start;
        while start < end
            && matches!(
                self.token_kind(start),
                Some(
                    Token::AtSign
                        | Token::Public
                        | Token::Private
                        | Token::Protected
                        | Token::Internal
                )
            )
        {
            start += self.skip_attribute(start, end);
        }
        if start >= end {
            return self.make(NodeKind::Raw, start, end, Vec::new());
        }
        let kind = self.classify_statement(start, end);
        let mut children = Vec::new();
        match kind {
            NodeKind::LetStatement => {
                if let Some(equals) = self.last_top_level(start, end, &[Token::Equals])
                    && let Some(expression) = self.build_expression(equals + 1, end)
                {
                    children.push(expression);
                }
            }
            NodeKind::ReturnStatement => {
                if let Some(expression) =
                    self.build_expression(start + 1, trim_terminator(self.tokens, start + 1, end))
                {
                    children.push(expression);
                }
            }
            NodeKind::AssignmentStatement => {
                if let Some(index) = self.last_assignment(start, end) {
                    if let Some(left) = self.build_expression(start, index) {
                        children.push(left);
                    }
                    if let Some(right) = self.build_expression(index + 1, end) {
                        children.push(right);
                    }
                }
            }
            NodeKind::IfStatement
            | NodeKind::WhileStatement
            | NodeKind::ForStatement
            | NodeKind::LoopStatement
            | NodeKind::MatchStatement => {
                self.collect_control_flow(start, end, &mut children);
            }
            NodeKind::ExpressionStatement => {
                if let Some(expression) =
                    self.build_expression(start, trim_terminator(self.tokens, start, end))
                {
                    children.push(expression);
                }
            }
            _ => {}
        }
        self.make(kind, start, end, children)
    }

    fn collect_control_flow(&self, start: usize, end: usize, children: &mut Vec<StructuredNode>) {
        let mut depth = 0usize;
        let mut index = start;
        let header_kind = self.token_kind(start).cloned();
        let header_end = match header_kind {
            Some(Token::If) | Some(Token::While) | Some(Token::For) | Some(Token::Loop)
            | Some(Token::Match) => start + 1,
            _ => start,
        };
        let mut seen_block = false;
        while index < end {
            let Some(token) = self.token_kind(index) else {
                break;
            };
            match token {
                Token::LeftBrace if depth == 0 => {
                    if let Some(close) = self.matching_close(index, end) {
                        if !seen_block
                            && header_end < index
                            && let Some(condition) = self.build_expression(header_end, index)
                        {
                            children.push(condition);
                        }
                        seen_block = true;
                        children.push(self.build_block(index, close + 1));
                        index = close + 1;
                        continue;
                    }
                }
                Token::LeftParen | Token::LeftBracket | Token::LeftBrace => depth += 1,
                Token::RightParen | Token::RightBracket | Token::RightBrace => {
                    depth = depth.saturating_sub(1);
                }
                Token::Else if depth == 0 => {
                    if matches!(self.token_kind(index + 1), Some(Token::If)) {
                        index += 2;
                    }
                    index += 1;
                    continue;
                }
                _ => {}
            }
            index += 1;
        }
    }

    fn classify_statement(&self, start: usize, end: usize) -> NodeKind {
        match self.token_kind(start) {
            Some(Token::AtSign) => {
                self.classify_statement(start + self.skip_attribute(start, end), end)
            }
            Some(Token::Let | Token::Val | Token::Var | Token::Const | Token::Constant) => {
                NodeKind::LetStatement
            }
            Some(Token::Return) => NodeKind::ReturnStatement,
            Some(Token::If) => NodeKind::IfStatement,
            Some(Token::While) => NodeKind::WhileStatement,
            Some(Token::For) => NodeKind::ForStatement,
            Some(Token::Loop) => NodeKind::LoopStatement,
            Some(Token::Match) => NodeKind::MatchStatement,
            Some(Token::Function) => NodeKind::Function,
            Some(_) | None => {
                if self.last_assignment(start, end).is_some() {
                    NodeKind::AssignmentStatement
                } else {
                    NodeKind::ExpressionStatement
                }
            }
        }
    }

    fn skip_attribute(&self, start: usize, end: usize) -> usize {
        let mut index = start;
        if !matches!(self.token_kind(index), Some(Token::AtSign)) {
            return 1;
        }
        index += 1;
        while index < end {
            match self.token_kind(index) {
                Some(Token::Ident(_)) | Some(Token::Dot) => index += 1,
                Some(Token::LeftParen) => {
                    if let Some(close) = self.matching_close(index, end) {
                        return close + 1 - start;
                    }
                    return end - start;
                }
                _ => break,
            }
        }
        index - start
    }

    fn build_expression(&self, start: usize, end: usize) -> Option<StructuredNode> {
        if start >= end {
            return None;
        }
        let mut best: Option<(u8, usize)> = None;
        let mut depth = 0usize;
        let mut index = start;
        while index < end {
            let Some(token) = self.token_kind(index) else {
                break;
            };
            match token {
                Token::LeftParen | Token::LeftBracket | Token::LeftBrace => depth += 1,
                Token::RightParen | Token::RightBracket | Token::RightBrace => {
                    depth = depth.saturating_sub(1);
                }
                _ if depth == 0 => {
                    if let Some(precedence) = binary_precedence(token)
                        && !self.is_prefix_position(start, index)
                        && best.is_none_or(|(current, _)| precedence <= current)
                    {
                        best = Some((precedence, index));
                    }
                }
                _ => {}
            }
            index += 1;
        }
        if let Some((_, operator)) = best {
            let left = self
                .build_expression(start, operator)
                .unwrap_or_else(|| self.make(NodeKind::Raw, start, operator, Vec::new()));
            let right = self
                .build_expression(operator + 1, end)
                .unwrap_or_else(|| self.make(NodeKind::Raw, operator + 1, end, Vec::new()));
            return Some(self.make(NodeKind::BinaryExpression, start, end, vec![left, right]));
        }

        if let Some(
            Token::Minus
            | Token::Plus
            | Token::NotOperator
            | Token::Tilde
            | Token::Asterisk
            | Token::Ampersand,
        ) = self.token_kind(start)
            && let Some(operand) = self.build_expression(start + 1, end)
        {
            return Some(self.make(NodeKind::UnaryExpression, start, end, vec![operand]));
        }

        if matches!(
            self.token_kind(end.saturating_sub(1)),
            Some(Token::RightParen)
        ) && let Some(open) = self.matching_open(start, end - 1)
        {
            if open == start {
                return self.build_expression(open + 1, end - 1);
            }
            let mut children = Vec::new();
            if let Some(callee) = self.build_expression(start, open) {
                children.push(callee);
            }
            for (argument_start, argument_end) in
                split_top_level(self.tokens, open + 1, end - 1, Token::Comma)
            {
                if let Some(argument) = self.build_expression(argument_start, argument_end) {
                    children.push(argument);
                }
            }
            return Some(self.make(NodeKind::CallExpression, start, end, children));
        }

        if matches!(
            self.token_kind(end.saturating_sub(1)),
            Some(Token::RightBracket)
        ) && let Some(open) = self.matching_open(start, end - 1)
            && open > start
        {
            let mut children = Vec::new();
            if let Some(base) = self.build_expression(start, open) {
                children.push(base);
            }
            if let Some(index_expression) = self.build_expression(open + 1, end - 1) {
                children.push(index_expression);
            }
            return Some(self.make(NodeKind::IndexExpression, start, end, children));
        }

        if let Some(dot) = self.last_top_level(start, end, &[Token::Dot])
            && dot > start
        {
            let mut children = Vec::new();
            if let Some(base) = self.build_expression(start, dot) {
                children.push(base);
            }
            return Some(self.make(NodeKind::FieldExpression, start, end, children));
        }

        let kind = if self.is_literal(start) {
            NodeKind::Literal
        } else {
            NodeKind::Identifier
        };
        Some(self.make(kind, start, end, Vec::new()))
    }

    fn is_prefix_position(&self, start: usize, index: usize) -> bool {
        if index == start {
            return true;
        }
        let Some(previous) = self.token_kind(index - 1) else {
            return true;
        };
        matches!(
            previous,
            Token::LeftParen
                | Token::LeftBracket
                | Token::LeftBrace
                | Token::Comma
                | Token::Colon
                | Token::Semicolon
                | Token::Equals
                | Token::PlusEquals
                | Token::MinusEquals
                | Token::AsteriskEquals
                | Token::SlashEquals
                | Token::PercentEquals
                | Token::CaretEquals
                | Token::DoubleEquals
                | Token::NotEquals
                | Token::LessThan
                | Token::GreaterThan
                | Token::LessThanEquals
                | Token::GreaterThanEquals
                | Token::AndAnd
                | Token::OrOr
                | Token::Plus
                | Token::Minus
                | Token::Asterisk
                | Token::Slash
                | Token::Percent
                | Token::Caret
                | Token::And
                | Token::Or
                | Token::Not
                | Token::Arrow
                | Token::FatArrow
                | Token::RangeInclusive
                | Token::RangeExclusive
                | Token::Return
                | Token::Throw
                | Token::In
                | Token::With
                | Token::Is
                | Token::Await
        )
    }

    fn is_literal(&self, start: usize) -> bool {
        matches!(
            self.token_kind(start),
            Some(
                Token::StringQuote
                    | Token::MultilineStringQuote
                    | Token::RawStringQuote
                    | Token::CharQuote
                    | Token::DecimalInt(_)
                    | Token::HexInt(_)
                    | Token::OctInt(_)
                    | Token::BinInt(_)
                    | Token::Float(_)
                    | Token::SuffixInt(_, _)
                    | Token::True
                    | Token::False
                    | Token::Null
            )
        )
    }

    fn last_assignment(&self, start: usize, end: usize) -> Option<usize> {
        self.last_top_level(
            start,
            end,
            &[
                Token::Equals,
                Token::PlusEquals,
                Token::MinusEquals,
                Token::AsteriskEquals,
                Token::SlashEquals,
                Token::PercentEquals,
                Token::CaretEquals,
                Token::AmpersandEquals,
                Token::PipeEquals,
                Token::LeftShiftEquals,
                Token::RightShiftEquals,
            ],
        )
    }

    fn matching_close(&self, open: usize, end: usize) -> Option<usize> {
        let mut depth = 0usize;
        for index in open..end {
            match self.token_kind(index)? {
                Token::LeftParen | Token::LeftBracket | Token::LeftBrace => depth += 1,
                Token::RightParen | Token::RightBracket | Token::RightBrace => {
                    depth = depth.saturating_sub(1);
                    if depth == 0 {
                        return Some(index);
                    }
                }
                _ => {}
            }
        }
        None
    }

    fn matching_open(&self, start: usize, close: usize) -> Option<usize> {
        let mut depth = 0usize;
        for index in (start..=close).rev() {
            match self.token_kind(index)? {
                Token::RightParen | Token::RightBracket | Token::RightBrace => depth += 1,
                Token::LeftParen | Token::LeftBracket | Token::LeftBrace => {
                    depth = depth.saturating_sub(1);
                    if depth == 0 {
                        return Some(index);
                    }
                }
                _ => {}
            }
        }
        None
    }

    fn last_top_level(&self, start: usize, end: usize, targets: &[Token]) -> Option<usize> {
        let mut depth = 0usize;
        let mut found = None;
        for index in start..end {
            match self.token_kind(index)? {
                Token::LeftParen | Token::LeftBracket | Token::LeftBrace => depth += 1,
                Token::RightParen | Token::RightBracket | Token::RightBrace => {
                    depth = depth.saturating_sub(1);
                }
                token if depth == 0 && targets.iter().any(|target| same_token(target, token)) => {
                    found = Some(index);
                }
                _ => {}
            }
        }
        found
    }
}

fn same_token(left: &Token, right: &Token) -> bool {
    std::mem::discriminant(left) == std::mem::discriminant(right)
}

fn item_node_kind(kind: ItemKind) -> NodeKind {
    match kind {
        ItemKind::Module => NodeKind::Module,
        ItemKind::Import => NodeKind::Import,
        ItemKind::Function => NodeKind::Function,
        ItemKind::Class => NodeKind::Class,
        ItemKind::Struct => NodeKind::Struct,
        ItemKind::Enum => NodeKind::Enum,
        ItemKind::Trait => NodeKind::Trait,
        ItemKind::Interface => NodeKind::Interface,
        ItemKind::Implement => NodeKind::Implement,
        ItemKind::TypeAlias => NodeKind::TypeAlias,
        ItemKind::Newtype => NodeKind::Newtype,
        ItemKind::Record => NodeKind::Record,
        ItemKind::Effect => NodeKind::Effect,
        ItemKind::Variable => NodeKind::Variable,
        ItemKind::Statement => NodeKind::TopLevelStatement,
        ItemKind::Unknown => NodeKind::Raw,
    }
}

fn trim_terminator(tokens: &[&SyntaxToken], start: usize, end: usize) -> usize {
    if end > start
        && matches!(
            tokens.get(end - 1).map(|token| &token.token),
            Some(Token::Semicolon)
        )
    {
        end - 1
    } else {
        end
    }
}

fn binary_precedence(token: &Token) -> Option<u8> {
    match token {
        Token::PipePipe => Some(1),
        Token::OrOr => Some(2),
        Token::AndAnd => Some(3),
        Token::DoubleEquals
        | Token::NotEquals
        | Token::LessThan
        | Token::GreaterThan
        | Token::LessThanEquals
        | Token::GreaterThanEquals
        | Token::Eq
        | Token::Ne => Some(4),
        Token::RangeInclusive | Token::RangeExclusive => Some(5),
        Token::Plus | Token::Minus | Token::Pipe => Some(6),
        Token::Asterisk | Token::Slash | Token::Percent => Some(7),
        Token::Caret => Some(8),
        _ => None,
    }
}

fn is_opening(token: &Token) -> bool {
    matches!(
        token,
        Token::LeftParen | Token::LeftBracket | Token::LeftBrace
    )
}

fn is_closing(token: &Token) -> bool {
    matches!(
        token,
        Token::RightParen | Token::RightBracket | Token::RightBrace
    )
}

fn can_end_statement(token: &Token) -> bool {
    !matches!(
        token,
        Token::Comma
            | Token::Dot
            | Token::DoubleColon
            | Token::Colon
            | Token::Equals
            | Token::PlusEquals
            | Token::MinusEquals
            | Token::AsteriskEquals
            | Token::SlashEquals
            | Token::PercentEquals
            | Token::CaretEquals
            | Token::AmpersandEquals
            | Token::PipeEquals
            | Token::LeftShiftEquals
            | Token::RightShiftEquals
            | Token::DoubleEquals
            | Token::NotEquals
            | Token::LessThan
            | Token::GreaterThan
            | Token::LessThanEquals
            | Token::GreaterThanEquals
            | Token::AndAnd
            | Token::OrOr
            | Token::Plus
            | Token::Minus
            | Token::Asterisk
            | Token::Slash
            | Token::Percent
            | Token::Caret
            | Token::And
            | Token::Or
            | Token::Not
            | Token::Pipe
            | Token::PipePipe
            | Token::Arrow
            | Token::FatArrow
            | Token::RangeInclusive
            | Token::RangeExclusive
            | Token::LeftParen
            | Token::LeftBracket
            | Token::LeftBrace
            | Token::Return
            | Token::Throw
            | Token::Let
            | Token::Val
            | Token::Var
            | Token::Const
            | Token::Constant
            | Token::If
            | Token::Else
            | Token::While
            | Token::For
            | Token::Match
            | Token::When
            | Token::Is
            | Token::In
            | Token::With
            | Token::Where
            | Token::As
    )
}

fn can_start_statement(token: &Token) -> bool {
    !matches!(
        token,
        Token::Comma
            | Token::Dot
            | Token::DoubleColon
            | Token::Colon
            | Token::Equals
            | Token::PlusEquals
            | Token::MinusEquals
            | Token::AsteriskEquals
            | Token::SlashEquals
            | Token::PercentEquals
            | Token::CaretEquals
            | Token::AmpersandEquals
            | Token::PipeEquals
            | Token::LeftShiftEquals
            | Token::RightShiftEquals
            | Token::DoubleEquals
            | Token::NotEquals
            | Token::LessThan
            | Token::GreaterThan
            | Token::LessThanEquals
            | Token::GreaterThanEquals
            | Token::AndAnd
            | Token::OrOr
            | Token::Plus
            | Token::Minus
            | Token::Asterisk
            | Token::Slash
            | Token::Percent
            | Token::Caret
            | Token::And
            | Token::Or
            | Token::Not
            | Token::Pipe
            | Token::PipePipe
            | Token::Arrow
            | Token::FatArrow
            | Token::RangeInclusive
            | Token::RangeExclusive
            | Token::LeftParen
            | Token::LeftBracket
            | Token::LeftBrace
            | Token::RightParen
            | Token::RightBracket
            | Token::RightBrace
            | Token::Else
            | Token::Catch
            | Token::Finally
            | Token::When
            | Token::Is
            | Token::In
            | Token::With
            | Token::Where
            | Token::As
    )
}

/// Splits a token range into statements at depth-zero boundaries.
fn statement_ranges(tokens: &[&SyntaxToken], start: usize, end: usize) -> Vec<(usize, usize)> {
    let mut ranges = Vec::new();
    let mut statement_start = start;
    let mut depth = 0usize;
    for index in start..end {
        let Some(token) = tokens.get(index) else {
            break;
        };
        if is_opening(&token.token) {
            depth += 1;
            continue;
        }
        if is_closing(&token.token) {
            depth = depth.saturating_sub(1);
        }
        if depth != 0 {
            continue;
        }
        let Some(next) = tokens.get(index + 1) else {
            break;
        };
        let boundary = matches!(token.token, Token::Semicolon)
            || (next.leading.contains('\n')
                && can_end_statement(&token.token)
                && can_start_statement(&next.token));
        if boundary {
            ranges.push((statement_start, index + 1));
            statement_start = index + 1;
        }
    }
    if statement_start < end {
        ranges.push((statement_start, end));
    }
    ranges
}

/// Splits `[start, end)` on `separator` tokens at delimiter depth zero.
fn split_top_level(
    tokens: &[&SyntaxToken],
    start: usize,
    end: usize,
    separator: Token,
) -> Vec<(usize, usize)> {
    let mut ranges = Vec::new();
    let mut depth = 0usize;
    let mut item_start = start;
    for index in start..end {
        let Some(token) = tokens.get(index) else {
            break;
        };
        if is_opening(&token.token) {
            depth += 1;
            continue;
        }
        if is_closing(&token.token) {
            depth = depth.saturating_sub(1);
            continue;
        }
        if depth == 0 && same_token(&separator, &token.token) {
            ranges.push((item_start, index));
            item_start = index + 1;
        }
    }
    if item_start < end {
        ranges.push((item_start, end));
    }
    ranges
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::SyntaxTree;

    const SOURCE: &str = r#"module demo;

export function add(a: integer, b: integer) -> integer {
    let sum = a + b
    if sum > 0 {
        return sum
    }
    print(sum)
}
"#;

    #[test]
    fn builds_declarations_statements_and_expressions() {
        let tree = SyntaxTree::parse(SOURCE);
        let structure = tree.structure();
        assert_eq!(structure.roots().len(), 2);
        assert_eq!(structure.roots()[0].kind(), NodeKind::Module);
        let function = &structure.roots()[1];
        assert_eq!(function.kind(), NodeKind::Function);

        let mut kinds = Vec::new();
        function.walk(&mut |node| kinds.push(node.kind()));
        assert!(kinds.contains(&NodeKind::ParameterList));
        assert!(kinds.contains(&NodeKind::Parameter));
        assert!(kinds.contains(&NodeKind::Block));
        assert!(kinds.contains(&NodeKind::LetStatement));
        assert!(kinds.contains(&NodeKind::BinaryExpression));
        assert!(kinds.contains(&NodeKind::IfStatement));
        assert!(kinds.contains(&NodeKind::ReturnStatement));
        assert!(kinds.contains(&NodeKind::CallExpression));
    }

    #[test]
    fn parameter_and_expression_ranges_are_ordered() {
        let tree = SyntaxTree::parse(SOURCE);
        let structure = tree.structure();
        let function = &structure.roots()[1];
        let parameters = function
            .children()
            .iter()
            .find(|node| node.kind() == NodeKind::ParameterList)
            .expect("parameter list");
        assert_eq!(parameters.children().len(), 2);
        assert!(parameters.children()[0].span().end <= parameters.children()[1].span().start);

        let block = function
            .children()
            .iter()
            .find(|node| node.kind() == NodeKind::Block)
            .expect("function body");
        assert_eq!(block.children().len(), 3);
        assert_eq!(block.children()[0].kind(), NodeKind::LetStatement);
        assert_eq!(block.children()[2].kind(), NodeKind::ExpressionStatement);
    }

    #[test]
    fn node_at_finds_the_deepest_node() {
        let tree = SyntaxTree::parse(SOURCE);
        let structure = tree.structure();
        let offset = SOURCE.find("a + b").expect("operator text") + 2;
        let node = structure.node_at(offset).expect("node at expression");
        assert_eq!(node.kind(), NodeKind::BinaryExpression);
    }

    #[test]
    fn every_token_is_covered_by_a_root() {
        let tree = SyntaxTree::parse(SOURCE);
        let structure = tree.structure();
        let tokens = tree.tokens();
        let mut covered = vec![false; tokens.len()];
        for root in structure.roots() {
            for slot in covered
                .iter_mut()
                .take(root.end_token())
                .skip(root.first_token())
            {
                *slot = true;
            }
        }
        for (index, token) in tokens.iter().enumerate() {
            if matches!(token.token, Token::Eof) {
                continue;
            }
            assert!(covered[index], "token {index} is not covered");
        }
    }

    #[test]
    fn children_are_nested() {
        let tree = SyntaxTree::parse(SOURCE);
        let structure = tree.structure();
        fn check(node: &StructuredNode) {
            for child in node.children() {
                assert!(child.first_token() >= node.first_token());
                assert!(child.end_token() <= node.end_token());
                check(child);
            }
        }
        for root in structure.roots() {
            check(root);
        }
    }
}

//! Lossless, idempotent source formatter driven by the token tree.
//!
//! The formatter never re-lexes and never rewrites token text, so strings,
//! interpolations, characters, and comments keep their exact bytes. It
//! normalizes only trivia:
//!
//! - indentation from brace nesting (four spaces, plus one continuation level
//!   inside parentheses/brackets),
//! - spaces between tokens on a line,
//! - block layout: a newline after `{` and after a statement-level `;`, and
//!   before `}`,
//! - blank-line runs collapse to at most one,
//! - every comment is preserved; trailing comments stay on their line and
//!   standalone comments are re-indented with their block.
//!
//! Formatting is idempotent: formatting already formatted output returns it
//! unchanged. Files with a lexer error are returned verbatim, because the
//! unlexable remainder is not part of the token stream and rewriting around it
//! could drop bytes.

use crate::{SyntaxToken, SyntaxTree, Token};

/// Formats X source using the lossless token tree.
///
/// Returns the input unchanged when the source contains a lexer error.
#[must_use]
pub fn format_source(source: &str) -> String {
    SyntaxTree::parse(source).format()
}

impl SyntaxTree {
    /// Formats this tree without changing any token text.
    #[must_use]
    pub fn format(&self) -> String {
        if self.has_error() {
            return self.source().to_string();
        }
        Formatter::new(self).run()
    }
}

struct Formatter<'a> {
    tokens: Vec<&'a SyntaxToken>,
    item_starts: Vec<bool>,
    out: String,
    brace_depth: usize,
    paren_depth: usize,
    bracket_depth: usize,
    prev: Option<&'a SyntaxToken>,
    prev_was_prefix: bool,
    prev_was_generic_open: bool,
    prev_was_generic_close: bool,
    generic_stack: Vec<bool>,
    string_mode: bool,
    interpolation_depth: usize,
    at_line_start: bool,
    pending_newline: bool,
}

impl<'a> Formatter<'a> {
    fn new(tree: &'a SyntaxTree) -> Self {
        let tokens = tree.tokens();
        let mut item_starts = vec![false; tokens.len()];
        let mut cursor = 0;
        for item in tree.items() {
            while cursor < tokens.len() && tokens[cursor].span.end <= item.span().start {
                cursor += 1;
            }
            if let Some(flag) = item_starts.get_mut(cursor) {
                *flag = true;
            }
        }
        Self {
            tokens,
            item_starts,
            out: String::with_capacity(tree.source().len()),
            brace_depth: 0,
            paren_depth: 0,
            bracket_depth: 0,
            prev: None,
            prev_was_prefix: false,
            prev_was_generic_open: false,
            prev_was_generic_close: false,
            generic_stack: Vec::new(),
            string_mode: false,
            interpolation_depth: 0,
            at_line_start: true,
            pending_newline: false,
        }
    }

    fn run(mut self) -> String {
        for index in 0..self.tokens.len() {
            let token = self.tokens[index];
            if matches!(token.token, Token::Eof) {
                self.emit_leading(token);
                break;
            }
            if self.string_mode {
                self.emit_in_string(token);
                continue;
            }

            self.emit_leading(token);

            if self.item_starts.get(index).copied().unwrap_or(false)
                && self.prev.is_some()
                && !self.at_line_start
            {
                self.newline();
            }

            if self.pending_newline {
                self.pending_newline = false;
                let empty_group = matches!(token.token, Token::RightBrace)
                    && self
                        .prev
                        .is_some_and(|previous| matches!(previous.token, Token::LeftBrace));
                if !empty_group && !self.suppress_newline_before(&token.token) {
                    self.newline();
                }
            }

            let closes_brace = matches!(token.token, Token::RightBrace);
            if closes_brace {
                self.brace_depth = self.brace_depth.saturating_sub(1);
            }
            if matches!(token.token, Token::RightParen) {
                self.paren_depth = self.paren_depth.saturating_sub(1);
            }
            if matches!(token.token, Token::RightBracket) {
                self.bracket_depth = self.bracket_depth.saturating_sub(1);
            }

            let empty_group = closes_brace
                && self
                    .prev
                    .is_some_and(|previous| matches!(previous.token, Token::LeftBrace));
            if closes_brace && !empty_group && !self.at_line_start {
                self.newline();
            }

            if self.at_line_start {
                self.write_indent();
            } else if let Some(previous) = self.prev
                && self.needs_space(previous, token)
            {
                self.out.push(' ');
            }

            self.out.push_str(&token.text);
            self.at_line_start = token.text.ends_with('\n');

            let was_prefix =
                self.is_prefix_operator(&token.token) && self.prefix_position(self.prev);
            let generic_open =
                matches!(token.token, Token::LessThan) && self.is_generic_open(self.prev);
            let generic_close = matches!(token.token, Token::GreaterThan);
            let generic_close_was_generic =
                generic_close && self.generic_stack.last() == Some(&true);

            match token.token {
                Token::LeftBrace => {
                    self.brace_depth += 1;
                    self.pending_newline = true;
                }
                Token::LeftParen => self.paren_depth += 1,
                Token::LeftBracket => self.bracket_depth += 1,
                Token::Semicolon if self.paren_depth == 0 => self.pending_newline = true,
                Token::RightBrace => self.pending_newline = true,
                _ => {}
            }

            if matches!(
                token.token,
                Token::StringQuote
                    | Token::MultilineStringQuote
                    | Token::RawStringQuote
                    | Token::CharQuote
            ) {
                self.string_mode = true;
            }
            if matches!(token.token, Token::InterpolateEnd) && self.interpolation_depth > 0 {
                self.interpolation_depth -= 1;
                if self.interpolation_depth == 0 {
                    self.string_mode = true;
                }
            }

            if generic_open {
                self.generic_stack.push(true);
            } else if generic_close {
                self.generic_stack.pop();
            } else if matches!(token.token, Token::LessThan) {
                self.generic_stack.push(false);
            }

            self.prev_was_prefix = was_prefix;
            self.prev_was_generic_open = generic_open;
            self.prev_was_generic_close = generic_close_was_generic;
            self.prev = Some(token);
        }

        if !self.out.is_empty() && !self.out.ends_with('\n') {
            self.out.push('\n');
        }
        self.out
    }

    /// Emits tokens while inside a string or character literal without any
    /// inserted whitespace.
    fn emit_in_string(&mut self, token: &'a SyntaxToken) {
        self.out.push_str(&token.leading);
        self.out.push_str(&token.text);
        self.at_line_start = token.text.ends_with('\n');
        match token.token {
            Token::InterpolateStart => {
                self.string_mode = false;
                self.interpolation_depth = 1;
            }
            Token::StringQuote
            | Token::MultilineStringQuote
            | Token::RawStringQuote
            | Token::CharQuote => {
                self.string_mode = false;
            }
            _ => {}
        }
        self.prev = Some(token);
        self.prev_was_prefix = false;
        self.prev_was_generic_open = false;
        self.prev_was_generic_close = false;
    }

    fn emit_leading(&mut self, token: &SyntaxToken) {
        let leading = token.leading.as_ref();
        if leading.is_empty() {
            return;
        }
        let mut parts = leading.split('\n');
        let first = parts.next().unwrap_or("");
        let rest: Vec<&str> = parts.collect();

        if rest.is_empty() {
            let trimmed = first.trim();
            if !trimmed.is_empty() {
                if self.prev.is_some() {
                    self.ensure_space();
                }
                self.out.push_str(trimmed);
            }
            return;
        }

        // Text before the first newline is a trailing comment on the previous
        // line (or whitespace, which canonical spacing replaces).
        let trailing = first.trim();
        if !trailing.is_empty() {
            if self.prev.is_some() {
                self.ensure_space();
            }
            self.out.push_str(trailing);
            if trailing.starts_with("//") {
                self.newline();
            }
        }

        let last_index = rest.len() - 1;
        let mut blank_pending = false;
        for (position, line) in rest.iter().enumerate() {
            if position == last_index {
                break;
            }
            let trimmed = line.trim();
            if trimmed.is_empty() {
                blank_pending = true;
                continue;
            }
            if blank_pending {
                self.blank_line();
                blank_pending = false;
            }
            self.newline_if_needed();
            self.write_indent();
            self.out.push_str(trimmed);
            self.newline();
        }

        self.newline_if_needed();
        if blank_pending {
            self.blank_line();
        }
    }

    fn suppress_newline_before(&self, token: &Token) -> bool {
        matches!(
            token,
            Token::Else
                | Token::Catch
                | Token::Finally
                | Token::Comma
                | Token::Semicolon
                | Token::RightParen
                | Token::RightBracket
                | Token::Dot
                | Token::DoubleColon
                | Token::QuestionMark
                | Token::Colon
                | Token::Plus
                | Token::Minus
                | Token::Asterisk
                | Token::Slash
                | Token::Percent
                | Token::Caret
                | Token::Equals
                | Token::DoubleEquals
                | Token::NotEquals
                | Token::LessThan
                | Token::GreaterThan
                | Token::LessThanEquals
                | Token::GreaterThanEquals
                | Token::AndAnd
                | Token::OrOr
                | Token::Pipe
                | Token::PipePipe
                | Token::Arrow
                | Token::FatArrow
                | Token::RangeInclusive
                | Token::RangeExclusive
        )
    }

    fn needs_space(&self, previous: &SyntaxToken, current: &SyntaxToken) -> bool {
        let previous_token = &previous.token;
        let current_token = &current.token;

        if matches!(
            current_token,
            Token::Comma
                | Token::Semicolon
                | Token::RightParen
                | Token::RightBracket
                | Token::RightBrace
                | Token::Dot
                | Token::DoubleColon
                | Token::QuestionMark
                | Token::InterpolateEnd
                | Token::Colon
        ) {
            return false;
        }

        if matches!(previous_token, Token::RightBrace)
            && matches!(current_token, Token::Else | Token::Catch | Token::Finally)
        {
            return true;
        }

        if matches!(
            previous_token,
            Token::Comma | Token::Semicolon | Token::Colon
        ) {
            return true;
        }

        if matches!(current_token, Token::LeftParen) {
            return is_control_keyword(previous_token);
        }

        if matches!(current_token, Token::LeftBracket) {
            if self.prev_was_generic_close {
                return false;
            }
            return !(is_atom(previous)
                || matches!(
                    previous_token,
                    Token::RightParen | Token::RightBracket | Token::QuestionMark
                ));
        }

        if matches!(current_token, Token::LeftBrace) {
            return !matches!(
                previous_token,
                Token::LeftParen
                    | Token::LeftBracket
                    | Token::LeftBrace
                    | Token::Dot
                    | Token::DoubleColon
                    | Token::AtSign
                    | Token::Hash
            );
        }

        if matches!(
            previous_token,
            Token::LeftParen
                | Token::LeftBracket
                | Token::LeftBrace
                | Token::Dot
                | Token::DoubleColon
                | Token::AtSign
                | Token::Hash
                | Token::InterpolateStart
        ) {
            return false;
        }

        if self.prev_was_prefix {
            return false;
        }

        let current_is_prefix = self.is_prefix_operator(current_token);
        if current_is_prefix {
            return !matches!(
                previous_token,
                Token::LeftParen
                    | Token::LeftBracket
                    | Token::LeftBrace
                    | Token::Comma
                    | Token::Colon
                    | Token::Semicolon
            );
        }

        if matches!(current_token, Token::LessThan) {
            return !is_type_name(&previous.text);
        }
        if matches!(current_token, Token::GreaterThan) {
            return self.generic_stack.last() != Some(&true)
                && !matches!(previous_token, Token::GreaterThan);
        }
        if self.prev_was_generic_open {
            return false;
        }
        if self.prev_was_generic_close {
            return !matches!(
                current_token,
                Token::LeftParen | Token::LeftBracket | Token::Dot | Token::DoubleColon
            ) && !matches!(
                current_token,
                Token::Comma | Token::Semicolon | Token::RightParen | Token::RightBracket
            );
        }

        if is_binary_operator(previous_token) || is_binary_operator(current_token) {
            return true;
        }

        if is_atom(previous) && is_atom(current) {
            return true;
        }

        is_atom(current) && matches!(previous_token, Token::RightBrace | Token::RightBracket)
    }

    fn is_generic_open(&self, previous: Option<&SyntaxToken>) -> bool {
        let Some(previous) = previous else {
            return false;
        };
        if is_type_name(&previous.text) {
            return true;
        }
        if matches!(previous.token, Token::GreaterThan) && self.prev_was_generic_close {
            return true;
        }
        matches!(previous.token, Token::Comma) && self.generic_stack.last() == Some(&true)
    }

    fn is_prefix_operator(&self, token: &Token) -> bool {
        matches!(
            token,
            Token::Minus
                | Token::Plus
                | Token::NotOperator
                | Token::Tilde
                | Token::Asterisk
                | Token::Ampersand
        )
    }

    fn prefix_position(&self, previous: Option<&SyntaxToken>) -> bool {
        let Some(previous) = previous else {
            return true;
        };
        matches!(
            previous.token,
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
                | Token::Wait
                | Token::Given
                | Token::Needs
        )
    }

    fn indent_level(&self) -> usize {
        let continuation = usize::from(self.paren_depth + self.bracket_depth > 0);
        self.brace_depth + continuation
    }

    fn write_indent(&mut self) {
        if !self.at_line_start {
            return;
        }
        for _ in 0..self.indent_level() {
            self.out.push_str("    ");
        }
        self.at_line_start = false;
    }

    fn ensure_space(&mut self) {
        if !self.out.is_empty()
            && !self.out.ends_with(' ')
            && !self.out.ends_with('\n')
            && !self.out.ends_with('\t')
        {
            self.out.push(' ');
        }
    }

    fn newline(&mut self) {
        while self.out.ends_with(' ') || self.out.ends_with('\t') {
            self.out.pop();
        }
        if !self.out.is_empty() && !self.out.ends_with('\n') {
            self.out.push('\n');
        }
        self.at_line_start = self.out.is_empty() || self.out.ends_with('\n');
    }

    fn newline_if_needed(&mut self) {
        if !self.out.is_empty() && !self.out.ends_with('\n') {
            self.newline();
        } else {
            self.at_line_start = self.out.is_empty() || self.out.ends_with('\n');
        }
    }

    fn blank_line(&mut self) {
        if self.out.is_empty() {
            return;
        }
        self.newline_if_needed();
        if !self.out.ends_with("\n\n") {
            self.out.push('\n');
        }
        self.at_line_start = true;
    }
}

fn is_control_keyword(token: &Token) -> bool {
    matches!(
        token,
        Token::If
            | Token::While
            | Token::For
            | Token::Match
            | Token::Return
            | Token::Throw
            | Token::Await
            | Token::Needs
            | Token::Given
            | Token::When
            | Token::Catch
    )
}

fn is_binary_operator(token: &Token) -> bool {
    matches!(
        token,
        Token::Plus
            | Token::Minus
            | Token::Asterisk
            | Token::Slash
            | Token::Percent
            | Token::Caret
            | Token::Equals
            | Token::DoubleEquals
            | Token::NotEquals
            | Token::LessThan
            | Token::GreaterThan
            | Token::LessThanEquals
            | Token::GreaterThanEquals
            | Token::AndAnd
            | Token::OrOr
            | Token::Pipe
            | Token::PipePipe
            | Token::Arrow
            | Token::FatArrow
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
            | Token::LeftShift
            | Token::RightShift
            | Token::Eq
            | Token::Ne
            | Token::And
            | Token::Or
    )
}

fn is_atom(token: &SyntaxToken) -> bool {
    if matches!(
        token.token,
        Token::StringQuote | Token::MultilineStringQuote | Token::RawStringQuote | Token::CharQuote
    ) {
        return true;
    }
    token
        .text
        .chars()
        .next()
        .is_some_and(|character| character.is_alphanumeric() || character == '_')
}

fn is_type_name(text: &str) -> bool {
    text.chars()
        .next()
        .is_some_and(|character| character.is_uppercase())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::SyntaxTree;

    const SAMPLE: &str = "// header\nmodule demo;\n\nexport function add(a: integer, b: integer) -> integer{\nlet pairs=[(1, 2),(3, 4)]\nif a>b{return a+ b}\n// tail comment\na+b\n}\n";

    #[test]
    fn formats_indentation_and_spacing() {
        let formatted = format_source(SAMPLE);
        assert_eq!(
            formatted,
            "// header\nmodule demo;\n\nexport function add(a: integer, b: integer) -> integer {\n    let pairs = [(1, 2), (3, 4)]\n    if a > b {\n        return a + b\n    }\n    // tail comment\n    a + b\n}\n"
        );
    }

    #[test]
    fn formatting_is_idempotent() {
        let once = format_source(SAMPLE);
        let twice = format_source(&once);
        assert_eq!(once, twice);
    }

    #[test]
    fn preserves_token_text_and_comments() {
        let original = SyntaxTree::parse(SAMPLE);
        let formatted = format_source(SAMPLE);
        let reparsed = SyntaxTree::parse(formatted.as_str());
        let original_texts: Vec<&str> = original
            .tokens()
            .iter()
            .map(|token| token.text.as_ref())
            .collect();
        let formatted_texts: Vec<&str> = reparsed
            .tokens()
            .iter()
            .map(|token| token.text.as_ref())
            .collect();
        assert_eq!(original_texts, formatted_texts);
        assert!(formatted.contains("// header"));
        assert!(formatted.contains("// tail comment"));
    }

    #[test]
    fn keeps_strings_and_interpolation_verbatim() {
        let source = "let s = \"sum: ${a + b}\"\nlet t = \"a  b\"\n";
        let formatted = format_source(source);
        assert!(formatted.contains("\"sum: ${a + b}\""), "{formatted}");
        assert!(formatted.contains("\"a  b\""), "{formatted}");
    }

    #[test]
    fn leaves_lexer_errors_untouched() {
        let source = "let s = \"unterminated\n";
        assert_eq!(format_source(source), source);
    }

    #[test]
    fn collapses_extra_blank_lines() {
        let formatted = format_source("let a = 1\n\n\n\nlet b = 2\n");
        assert_eq!(formatted, "let a = 1\n\nlet b = 2\n");
    }
}

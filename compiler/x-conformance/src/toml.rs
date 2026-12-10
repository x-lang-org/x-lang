//! Minimal TOML subset for conformance cases.
//!
//! The project deliberately avoids a TOML dependency. Conformance files only
//! need section headers, bare keys, basic/literal strings (including multi-line
//! forms), integers, booleans, and arrays of those values; this parser accepts
//! exactly that and rejects everything else with a location.

use std::collections::BTreeMap;
use std::fmt;

/// A conformance-case TOML value.
#[derive(Clone, Debug, PartialEq)]
pub enum Value {
    /// Basic or literal string.
    String(String),
    /// Signed integer.
    Integer(i64),
    /// Boolean.
    Bool(bool),
    /// Ordered array.
    Array(Vec<Value>),
}

/// Parsed TOML document: section -> key -> value.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Document {
    sections: BTreeMap<String, BTreeMap<String, Value>>,
}

impl Document {
    /// Returns the value at `section.key`.
    #[must_use]
    pub fn get(&self, section: &str, key: &str) -> Option<&Value> {
        self.sections.get(section)?.get(key)
    }

    /// Returns all keys in a section.
    #[must_use]
    pub fn section(&self, section: &str) -> Option<&BTreeMap<String, Value>> {
        self.sections.get(section)
    }
}

/// A TOML syntax error with a one-based line and column.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TomlError {
    /// One-based line.
    pub line: usize,
    /// One-based column.
    pub column: usize,
    /// Human-readable reason.
    pub message: String,
}

impl fmt::Display for TomlError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}:{}: {}", self.line, self.column, self.message)
    }
}

impl std::error::Error for TomlError {}

/// Parses the supported TOML subset.
///
/// # Errors
///
/// Returns [`TomlError`] for malformed input or unsupported syntax.
pub fn parse(input: &str) -> Result<Document, TomlError> {
    Parser::new(input).parse()
}

struct Parser<'a> {
    input: &'a [u8],
    index: usize,
    line: usize,
    column: usize,
}

impl<'a> Parser<'a> {
    fn new(input: &'a str) -> Self {
        Self {
            input: input.as_bytes(),
            index: 0,
            line: 1,
            column: 1,
        }
    }

    fn parse(mut self) -> Result<Document, TomlError> {
        let mut document = Document::default();
        let mut section: Option<String> = None;
        loop {
            self.skip_blank_lines();
            let Some(byte) = self.peek() else {
                return Ok(document);
            };
            if byte == b'[' {
                let name = self.parse_section()?;
                if document.sections.contains_key(&name) {
                    return Err(self.error("duplicate section"));
                }
                document.sections.insert(name.clone(), BTreeMap::new());
                section = Some(name);
            } else {
                let name = section
                    .clone()
                    .ok_or_else(|| self.error("key outside a section"))?;
                let key = self.parse_key()?;
                self.skip_spaces();
                self.expect(b'=')?;
                self.skip_spaces();
                let value = self.parse_value()?;
                self.skip_spaces();
                self.skip_comment();
                self.skip_line_end()?;
                let table = document
                    .sections
                    .get_mut(&name)
                    .ok_or_else(|| self.error("missing section"))?;
                if table.insert(key.clone(), value).is_some() {
                    return Err(self.error(&format!("duplicate key `{key}`")));
                }
            }
        }
    }

    fn parse_section(&mut self) -> Result<String, TomlError> {
        self.expect(b'[')?;
        let start = self.index;
        while matches!(self.peek(), Some(byte) if is_bare(byte)) {
            self.bump();
        }
        let name = self.text(start, self.index)?;
        self.skip_spaces();
        self.expect(b']')?;
        self.skip_spaces();
        self.skip_comment();
        self.skip_line_end()?;
        if name.is_empty() {
            return Err(self.error("empty section name"));
        }
        Ok(name)
    }

    fn parse_key(&mut self) -> Result<String, TomlError> {
        let start = self.index;
        while matches!(self.peek(), Some(byte) if is_bare(byte)) {
            self.bump();
        }
        let key = self.text(start, self.index)?;
        if key.is_empty() {
            return Err(self.error("empty key"));
        }
        Ok(key)
    }

    fn parse_value(&mut self) -> Result<Value, TomlError> {
        match self.peek() {
            Some(b'"') => self.parse_basic_string().map(Value::String),
            Some(b'\'') => self.parse_literal_string().map(Value::String),
            Some(b'[') => self.parse_array(),
            Some(b't') | Some(b'f') => self.parse_bool(),
            Some(b'-' | b'+' | b'0'..=b'9') => self.parse_integer(),
            Some(_) => Err(self.error("unsupported value")),
            None => Err(self.error("expected a value")),
        }
    }

    fn parse_basic_string(&mut self) -> Result<String, TomlError> {
        self.expect(b'"')?;
        let triple = self.peek() == Some(b'"') && self.peek_at(1) == Some(b'"');
        if triple {
            self.bump();
            self.bump();
            if self.peek() == Some(b'\n') {
                self.bump();
            } else if self.peek() == Some(b'\r') && self.peek_at(1) == Some(b'\n') {
                self.bump();
                self.bump();
            }
        }
        let mut out = Vec::new();
        loop {
            let Some(byte) = self.peek() else {
                return Err(self.error("unterminated string"));
            };
            if triple {
                if byte == b'"' && self.peek_at(1) == Some(b'"') && self.peek_at(2) == Some(b'"') {
                    self.bump();
                    self.bump();
                    self.bump();
                    return self.finish_string(out);
                }
            } else if byte == b'"' {
                self.bump();
                return self.finish_string(out);
            }
            if !triple && matches!(byte, b'\n' | b'\r') {
                return Err(self.error("newline in single-line string"));
            }
            if byte == b'\\' {
                self.bump();
                self.parse_escape(&mut out)?;
            } else {
                out.push(byte);
                self.bump();
            }
        }
    }

    fn parse_literal_string(&mut self) -> Result<String, TomlError> {
        self.expect(b'\'')?;
        let triple = self.peek() == Some(b'\'') && self.peek_at(1) == Some(b'\'');
        if triple {
            self.bump();
            self.bump();
            if self.peek() == Some(b'\n') {
                self.bump();
            }
        }
        let mut out = Vec::new();
        loop {
            let Some(byte) = self.peek() else {
                return Err(self.error("unterminated literal string"));
            };
            if triple {
                if byte == b'\'' && self.peek_at(1) == Some(b'\'') && self.peek_at(2) == Some(b'\'')
                {
                    self.bump();
                    self.bump();
                    self.bump();
                    return self.finish_string(out);
                }
            } else if byte == b'\'' {
                self.bump();
                return self.finish_string(out);
            }
            if !triple && matches!(byte, b'\n' | b'\r') {
                return Err(self.error("newline in single-line literal string"));
            }
            out.push(byte);
            self.bump();
        }
    }

    fn parse_escape(&mut self, out: &mut Vec<u8>) -> Result<(), TomlError> {
        let Some(byte) = self.peek() else {
            return Err(self.error("unterminated escape"));
        };
        self.bump();
        let ch = match byte {
            b'b' => '\u{8}',
            b't' => '\t',
            b'n' => '\n',
            b'f' => '\u{c}',
            b'r' => '\r',
            b'"' => '"',
            b'\\' => '\\',
            b'u' => self.parse_unicode_escape(4)?,
            b'U' => self.parse_unicode_escape(8)?,
            _ => return Err(self.error("unknown escape")),
        };
        let mut buffer = [0u8; 4];
        out.extend_from_slice(ch.encode_utf8(&mut buffer).as_bytes());
        Ok(())
    }

    fn parse_unicode_escape(&mut self, digits: usize) -> Result<char, TomlError> {
        let mut code = 0u32;
        for _ in 0..digits {
            let Some(byte) = self.peek() else {
                return Err(self.error("short unicode escape"));
            };
            let Some(value) = (byte as char).to_digit(16) else {
                return Err(self.error("invalid unicode escape"));
            };
            code = code * 16 + value;
            self.bump();
        }
        char::from_u32(code).ok_or_else(|| self.error("invalid unicode scalar"))
    }

    fn parse_array(&mut self) -> Result<Value, TomlError> {
        self.expect(b'[')?;
        let mut values = Vec::new();
        loop {
            self.skip_array_space();
            if self.peek() == Some(b']') {
                self.bump();
                return Ok(Value::Array(values));
            }
            let value = self.parse_value()?;
            values.push(value);
            self.skip_array_space();
            match self.peek() {
                Some(b',') => {
                    self.bump();
                }
                Some(b']') => {
                    self.bump();
                    return Ok(Value::Array(values));
                }
                _ => return Err(self.error("expected `,` or `]` in array")),
            }
        }
    }

    fn parse_bool(&mut self) -> Result<Value, TomlError> {
        for (text, value) in [("true", true), ("false", false)] {
            if self.starts_with(text.as_bytes()) {
                for _ in 0..text.len() {
                    self.bump();
                }
                if matches!(self.peek(), Some(byte) if is_bare(byte)) {
                    return Err(self.error("invalid boolean"));
                }
                return Ok(Value::Bool(value));
            }
        }
        Err(self.error("invalid boolean"))
    }

    fn parse_integer(&mut self) -> Result<Value, TomlError> {
        let start = self.index;
        if matches!(self.peek(), Some(b'-' | b'+')) {
            self.bump();
        }
        let digits_start = self.index;
        while matches!(self.peek(), Some(byte) if byte.is_ascii_digit() || byte == b'_') {
            self.bump();
        }
        if self.index == digits_start {
            return Err(self.error("expected digits"));
        }
        let raw = self.text(start, self.index)?;
        let cleaned: String = raw.chars().filter(|ch| *ch != '_').collect();
        cleaned
            .parse::<i64>()
            .map(Value::Integer)
            .map_err(|_| self.error("integer out of range"))
    }

    fn finish_string(&mut self, bytes: Vec<u8>) -> Result<String, TomlError> {
        String::from_utf8(bytes).map_err(|_| self.error("string is not valid UTF-8"))
    }

    fn text(&self, start: usize, end: usize) -> Result<String, TomlError> {
        String::from_utf8(self.input[start..end].to_vec())
            .map_err(|_| self.error("text is not valid UTF-8"))
    }

    fn starts_with(&self, text: &[u8]) -> bool {
        self.input[self.index..].starts_with(text)
    }

    fn peek(&self) -> Option<u8> {
        self.input.get(self.index).copied()
    }

    fn peek_at(&self, offset: usize) -> Option<u8> {
        self.input.get(self.index + offset).copied()
    }

    fn bump(&mut self) {
        if let Some(byte) = self.peek() {
            self.index += 1;
            if byte == b'\n' {
                self.line += 1;
                self.column = 1;
            } else {
                self.column += 1;
            }
        }
    }

    fn expect(&mut self, byte: u8) -> Result<(), TomlError> {
        if self.peek() == Some(byte) {
            self.bump();
            Ok(())
        } else {
            Err(self.error(&format!("expected `{}`", byte as char)))
        }
    }

    fn skip_spaces(&mut self) {
        while matches!(self.peek(), Some(b' ' | b'\t')) {
            self.bump();
        }
    }

    fn skip_comment(&mut self) {
        if self.peek() == Some(b'#') {
            while !matches!(self.peek(), None | Some(b'\n')) {
                self.bump();
            }
        }
    }

    fn skip_blank_lines(&mut self) {
        loop {
            self.skip_spaces();
            self.skip_comment();
            if matches!(self.peek(), Some(b'\n' | b'\r')) {
                self.bump();
            } else {
                return;
            }
        }
    }

    fn skip_array_space(&mut self) {
        loop {
            self.skip_spaces();
            self.skip_comment();
            if matches!(self.peek(), Some(b'\n' | b'\r')) {
                self.bump();
            } else {
                return;
            }
        }
    }

    fn skip_line_end(&mut self) -> Result<(), TomlError> {
        match self.peek() {
            None => Ok(()),
            Some(b'\r') => {
                self.bump();
                if self.peek() == Some(b'\n') {
                    self.bump();
                }
                Ok(())
            }
            Some(b'\n') => {
                self.bump();
                Ok(())
            }
            _ => Err(self.error("expected end of line")),
        }
    }

    fn error(&self, message: &str) -> TomlError {
        TomlError {
            line: self.line,
            column: self.column,
            message: message.to_string(),
        }
    }
}

fn is_bare(byte: u8) -> bool {
    byte.is_ascii_alphanumeric() || matches!(byte, b'_' | b'-' | b'.')
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_sections_strings_and_arrays() {
        let document = parse(
            r#"
# comment
[case]
id = "core/add"
source = """
function main() {
    print(1 + 2)
}
"""
stdout = "3\n"
exit_code = 0

[targets]
tier1 = ["native", "zig"]
tier2 = []
"#,
        )
        .expect("valid TOML");

        assert_eq!(
            document.get("case", "id"),
            Some(&Value::String("core/add".to_string()))
        );
        assert_eq!(
            document.get("case", "stdout"),
            Some(&Value::String("3\n".to_string()))
        );
        assert_eq!(document.get("case", "exit_code"), Some(&Value::Integer(0)));
        assert_eq!(
            document.get("targets", "tier1"),
            Some(&Value::Array(vec![
                Value::String("native".to_string()),
                Value::String("zig".to_string()),
            ]))
        );
        assert_eq!(
            document.get("targets", "tier2"),
            Some(&Value::Array(Vec::new()))
        );
    }

    #[test]
    fn triple_quoted_source_keeps_braces_and_newlines() {
        let document = parse("[case]\nsource = \"\"\"\nfn main() {\n  print(\"x\")\n}\n\"\"\"\n")
            .expect("valid TOML");
        assert_eq!(
            document.get("case", "source"),
            Some(&Value::String(
                "fn main() {\n  print(\"x\")\n}\n".to_string()
            ))
        );
    }

    #[test]
    fn duplicate_keys_and_unsupported_values_are_errors() {
        assert!(parse("[case]\nid = \"a\"\nid = \"b\"\n").is_err());
        assert!(parse("[case]\nvalue = 1.5\n").is_err());
        assert!(parse("key = 1\n").is_err());
    }
}

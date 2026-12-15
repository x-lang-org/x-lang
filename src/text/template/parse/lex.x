// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/text/template/parse/lex.x
module parse

import fmt
import strings
import unicode
import unicode.utf8

// Item represents a token or text string returned from the scanner.
struct Item {
    typ: ItemType,
    pos: Pos,
    val: string,
    line: integer,
}

export function (i: Item).string() -> string {
    when {
        i.typ == ITEM_EOF => {
            return "EOF"
        }
        i.typ == ITEM_ERROR => {
            return i.val
        }
        i.typ > ITEM_KEYWORD => {
            return fmt::sprintf("<%s>", i.val)
        }
        i.val.length() > 10 => {
            return fmt::sprintf("%.10q...", i.val)
        }
    }
    return fmt::sprintf("%q", i.val)
}

// ItemType identifies the type of lex items.
type ItemType = integer

const ITEM_ERROR: ItemType = 0

const ITEM_BOOL: ItemType = 1

const ITEM_CHAR: ItemType = 2

const ITEM_CHAR_CONSTANT: ItemType = 3

const ITEM_COMMENT: ItemType = 4

const ITEM_COMPLEX: ItemType = 5

const ITEM_ASSIGN: ItemType = 6

const ITEM_DECLARE: ItemType = 7

const ITEM_EOF: ItemType = 8

const ITEM_FIELD: ItemType = 9

const ITEM_IDENTIFIER: ItemType = 10

const ITEM_LEFT_DELIM: ItemType = 11

const ITEM_LEFT_PAREN: ItemType = 12

const ITEM_NUMBER: ItemType = 13

const ITEM_PIPE: ItemType = 14

const ITEM_RAW_STRING: ItemType = 15

const ITEM_RIGHT_DELIM: ItemType = 16

const ITEM_RIGHT_PAREN: ItemType = 17

const ITEM_SPACE: ItemType = 18

const ITEM_STRING: ItemType = 19

const ITEM_TEXT: ItemType = 20

const ITEM_VARIABLE: ItemType = 21

// Keywords appear after all the rest.
const ITEM_KEYWORD: ItemType = 22

const ITEM_BLOCK: ItemType = 23

const ITEM_BREAK: ItemType = 24

const ITEM_CONTINUE: ItemType = 25

const ITEM_DOT: ItemType = 26

const ITEM_DEFINE: ItemType = 27

const ITEM_ELSE: ItemType = 28

const ITEM_END: ItemType = 29

const ITEM_IF: ItemType = 30

const ITEM_NIL: ItemType = 31

const ITEM_RANGE: ItemType = 32

const ITEM_TEMPLATE: ItemType = 33

const ITEM_WITH: ItemType = 34

let key: {string: ItemType} = {
    ".": ITEM_DOT,
    "block": ITEM_BLOCK,
    "break": ITEM_BREAK,
    "continue": ITEM_CONTINUE,
    "define": ITEM_DEFINE,
    "else": ITEM_ELSE,
    "end": ITEM_END,
    "if": ITEM_IF,
    "range": ITEM_RANGE,
    "nil": ITEM_NIL,
    "template": ITEM_TEMPLATE,
    "with": ITEM_WITH,
}

const EOF = -1

const SPACE_CHARS = " \t\r\n"

const TRIM_MARKER = '-'

const TRIM_MARKER_LEN = (1 + 1) as Pos

// StateFn represents the state of the scanner as a function that returns the next state.
type StateFn = (&Lexer) -> StateFn

// Lexer holds the state of the scanner.
struct Lexer {
    name: string,
    input: string,
    left_delim: string,
    right_delim: string,
    pos: Pos,
    start: Pos,
    at_eof: boolean,
    paren_depth: integer,
    line: integer,
    start_line: integer,
    item: Item,
    inside_action: boolean,
    options: LexOptions,
}

// LexOptions control behavior of the lexer. All default to false.
struct LexOptions {
    emit_comment: boolean,
    break_ok: boolean,
    continue_ok: boolean,
}

// Lexer.next returns the next character in the input.
function (mutable l: &Lexer).next() -> character {
    if l.pos as integer >= l.input.length() {
        l.at_eof = true
        return EOF
    }
    let (r, w) = utf8::decode_rune_in_string(l.input[l.pos..])
    l.pos += w as Pos
    if r == '\n' {
        l.line += 1
    }
    return r
}

// Lexer.peek returns but does not consume the next character in the input.
function (mutable l: &Lexer).peek() -> character {
    let r = l.next()
    l.backup()
    return r
}

// Lexer.backup steps back one character.
function (mutable l: &Lexer).backup() {
    if not l.at_eof and l.pos > 0 {
        let (r, w) = utf8::decode_last_rune_in_string(l.input[..<l.pos])
        l.pos -= w as Pos
        if r == '\n' {
            l.line -= 1
        }
    }
}

// Lexer.this_item returns the item at the current input point with the specified type
// and advances the input.
function (mutable l: &Lexer).this_item(t: ItemType) -> Item {
    let i = Item { typ: t, pos: l.start, val: l.input[l.start..<l.pos], line: l.start_line }
    l.start = l.pos
    l.start_line = l.line
    return i
}

// Lexer.emit passes the trailing text as an item back to the parser.
function (mutable l: &Lexer).emit(t: ItemType) -> StateFn {
    return l.emit_item(l.this_item(t))
}

// Lexer.emit_item passes the specified item to the parser.
function (mutable l: &Lexer).emit_item(i: Item) -> StateFn {
    l.item = i
    return nil
}

// Lexer.ignore skips over the pending input before this point.
// It tracks newlines in the ignored text, so use it only
// for text that is skipped without calling l.next.
function (mutable l: &Lexer).ignore() {
    l.line += strings::count(l.input[l.start..<l.pos], "\n")
    l.start = l.pos
    l.start_line = l.line
}

// Lexer.accept consumes the next character if it's from the valid set.
function (mutable l: &Lexer).accept(valid: string) -> boolean {
    if strings::contains_rune(valid, l.next()) {
        return true
    }
    l.backup()
    return false
}

// Lexer.accept_run consumes a run of characters from the valid set.
function (mutable l: &Lexer).accept_run(valid: string) {
    while strings::contains_rune(valid, l.next()) {
    }
    l.backup()
}

// Lexer.errorf returns an error token and terminates the scan by passing
// back a nil pointer that will be the next state, terminating l.nextItem.
function (mutable l: &Lexer).errorf(format: string, args: [any]...) -> StateFn {
    l.item = Item { typ: ITEM_ERROR, pos: l.start, val: fmt::sprintf(format, args...), line: l.start_line }
    l.start = 0
    l.pos = 0
    l.input = l.input[..<0]
    return nil
}

// Lexer.next_item returns the next item from the input.
// Called by the parser, not in the lexing task.
function (mutable l: &Lexer).next_item() -> Item {
    l.item = Item { typ: ITEM_EOF, pos: l.pos, val: "EOF", line: l.start_line }
    let mutable state = lex_text
    if l.inside_action {
        state = lex_inside_action
    }
    loop {
        state = state(l)
        if state == nil {
            return l.item
        }
    }
}

// lex creates a new scanner for the input string.
function lex(name: string, input: string, mutable left: string, mutable right: string) -> &Lexer {
    if left == "" {
        left = DEFAULT_LEFT_DELIM
    }
    if right == "" {
        right = DEFAULT_RIGHT_DELIM
    }
    let l = &Lexer { name: name, input: input, left_delim: left, right_delim: right, line: 1, start_line: 1, inside_action: false }
    return l
}

const DEFAULT_LEFT_DELIM = "{{"

const DEFAULT_RIGHT_DELIM = "}}"

const LEFT_COMMENT = "/*"

const RIGHT_COMMENT = "*/"

// lex_text scans until an opening action delimiter, "{{".
function lex_text(mutable l: &Lexer) -> StateFn {
    {
        let x = strings::index(l.input[l.pos..], l.left_delim)
        if x >= 0 {
            if x > 0 {
                l.pos += x as Pos
                let mutable trim_length = 0 as Pos
                let delim_end = l.pos + (l.left_delim.length() as Pos)
                if has_left_trim_marker(l.input[delim_end..]) {
                    trim_length = right_trim_length(l.input[l.start..<l.pos])
                }
                l.pos -= trim_length
                l.line += strings::count(l.input[l.start..<l.pos], "\n")
                let i = l.this_item(ITEM_TEXT)
                l.pos += trim_length
                l.ignore()
                if i.val.length() > 0 {
                    return l.emit_item(i)
                }
            }
            return lex_left_delim
        }
    }
    l.pos = l.input.length() as Pos
    if l.pos > l.start {
        l.line += strings::count(l.input[l.start..<l.pos], "\n")
        return l.emit(ITEM_TEXT)
    }
    return l.emit(ITEM_EOF)
}

// right_trim_length returns the length of the spaces at the end of the string.
function right_trim_length(s: string) -> Pos {
    return (s.length() - strings::trim_right(s, SPACE_CHARS).length()) as Pos
}

// Lexer.at_right_delim reports whether the lexer is at a right delimiter, possibly preceded by a trim marker.
function (l: &Lexer).at_right_delim() -> (boolean, boolean) {
    if has_right_trim_marker(l.input[l.pos..]) and strings::has_prefix(l.input[l.pos + TRIM_MARKER_LEN..], l.right_delim) {
        return (true, true)
    }
    if strings::has_prefix(l.input[l.pos..], l.right_delim) {
        return (true, false)
    }
    return (false, false)
}

// left_trim_length returns the length of the spaces at the beginning of the string.
function left_trim_length(s: string) -> Pos {
    return (s.length() - strings::trim_left(s, SPACE_CHARS).length()) as Pos
}

// lex_left_delim scans the left delimiter, which is known to be present, possibly with a trim marker.
// (The text to be trimmed has already been emitted.)
function lex_left_delim(mutable l: &Lexer) -> StateFn {
    l.pos += l.left_delim.length() as Pos
    let trim_space = has_left_trim_marker(l.input[l.pos..])
    let mutable after_marker = 0 as Pos
    if trim_space {
        after_marker = TRIM_MARKER_LEN
    }
    if strings::has_prefix(l.input[l.pos + after_marker..], LEFT_COMMENT) {
        l.pos += after_marker
        l.ignore()
        return lex_comment
    }
    let i = l.this_item(ITEM_LEFT_DELIM)
    l.inside_action = true
    l.pos += after_marker
    l.ignore()
    l.paren_depth = 0
    return l.emit_item(i)
}

// lex_comment scans a comment. The left comment marker is known to be present.
function lex_comment(mutable l: &Lexer) -> StateFn {
    l.pos += LEFT_COMMENT.length() as Pos
    let x = strings::index(l.input[l.pos..], RIGHT_COMMENT)
    if x < 0 {
        return l.errorf("unclosed comment")
    }
    l.pos += (x + RIGHT_COMMENT.length()) as Pos
    let (delim, trim_space) = l.at_right_delim()
    if not delim {
        return l.errorf("comment ends before closing delimiter")
    }
    l.line += strings::count(l.input[l.start..<l.pos], "\n")
    let i = l.this_item(ITEM_COMMENT)
    if trim_space {
        l.pos += TRIM_MARKER_LEN
    }
    l.pos += l.right_delim.length() as Pos
    if trim_space {
        l.pos += left_trim_length(l.input[l.pos..])
    }
    l.ignore()
    if l.options.emit_comment {
        return l.emit_item(i)
    }
    return lex_text
}

// lex_right_delim scans the right delimiter, which is known to be present, possibly with a trim marker.
function lex_right_delim(mutable l: &Lexer) -> StateFn {
    let (_, trim_space) = l.at_right_delim()
    if trim_space {
        l.pos += TRIM_MARKER_LEN
        l.ignore()
    }
    l.pos += l.right_delim.length() as Pos
    let i = l.this_item(ITEM_RIGHT_DELIM)
    if trim_space {
        l.pos += left_trim_length(l.input[l.pos..])
        l.ignore()
    }
    l.inside_action = false
    return l.emit_item(i)
}

// lex_inside_action scans the elements inside action delimiters.
function lex_inside_action(mutable l: &Lexer) -> StateFn {
    let (delim, _) = l.at_right_delim()
    if delim {
        if l.paren_depth == 0 {
            return lex_right_delim
        }
        return l.errorf("unclosed left paren")
    }
    {
        let r = l.next()
        when {
            r == EOF => {
                return l.errorf("unclosed action")
            }
            is_space(r) => {
                l.backup()
                return lex_space
            }
            r == '=' => {
                return l.emit(ITEM_ASSIGN)
            }
            r == ':' => {
                if l.next() != '=' {
                    return l.errorf("expected :=")
                }
                return l.emit(ITEM_DECLARE)
            }
            r == '|' => {
                return l.emit(ITEM_PIPE)
            }
            r == '"' => {
                return lex_quote
            }
            r == '`' => {
                return lex_raw_quote
            }
            r == '$' => {
                return lex_variable
            }
            r == '\'' => {
                return lex_char
            }
            r == '.' => {
                if l.pos < l.input.length() as Pos {
                    let r = l.input[l.pos]
                    if r < '0' or '9' < r {
                        return lex_field
                    }
                }
                {
                    l.backup()
                    return lex_number
                }
            }
            r == '+' or r == '-' or ('0' <= r and r <= '9') => {
                l.backup()
                return lex_number
            }
            is_alpha_numeric(r) => {
                l.backup()
                return lex_identifier
            }
            r == '(' => {
                l.paren_depth += 1
                return l.emit(ITEM_LEFT_PAREN)
            }
            r == ')' => {
                l.paren_depth -= 1
                if l.paren_depth < 0 {
                    return l.errorf("unexpected right paren")
                }
                return l.emit(ITEM_RIGHT_PAREN)
            }
            r <= unicode::MAX_ASCII and unicode::is_print(r) => {
                return l.emit(ITEM_CHAR)
            }
            _ => {
                return l.errorf("unrecognized character in action: %#U", r)
            }
        }
    }
}

// lex_space scans a run of space characters.
// We have not consumed the first space, which is known to be present.
// Take care if there is a trim-marked right delimiter, which starts with a space.
function lex_space(mutable l: &Lexer) -> StateFn {
    let mutable r: character = '\0'
    let mutable num_spaces: integer = 0
    loop {
        r = l.peek()
        if not is_space(r) {
            break
        }
        l.next()
        num_spaces += 1
    }
    if has_right_trim_marker(l.input[l.pos - 1..]) and strings::has_prefix(l.input[l.pos - 1 + TRIM_MARKER_LEN..], l.right_delim) {
        l.backup()
        if num_spaces == 1 {
            return lex_right_delim
        }
    }
    return l.emit(ITEM_SPACE)
}

// lex_identifier scans an alphanumeric.
function lex_identifier(mutable l: &Lexer) -> StateFn {
    loop {
        {
            let r = l.next()
            when {
                is_alpha_numeric(r) => {
                }
                _ => {
                    l.backup()
                    let word = l.input[l.start..<l.pos]
                    if not l.at_terminator() {
                        return l.errorf("bad character %#U", r)
                    }
                    when {
                        key[word] > ITEM_KEYWORD => {
                            let item = key[word]
                            if (item == ITEM_BREAK and not l.options.break_ok) or (item == ITEM_CONTINUE and not l.options.continue_ok) {
                                return l.emit(ITEM_IDENTIFIER)
                            }
                            return l.emit(item)
                        }
                        word[0] == '.' => {
                            return l.emit(ITEM_FIELD)
                        }
                        word == "true" | word == "false" => {
                            return l.emit(ITEM_BOOL)
                        }
                        _ => {
                            return l.emit(ITEM_IDENTIFIER)
                        }
                    }
                }
            }
        }
    }
}

// lex_field scans a field: .Alphanumeric.
// The . has been scanned.
function lex_field(l: &Lexer) -> StateFn {
    return lex_field_or_variable(l, ITEM_FIELD)
}

// lex_variable scans a Variable: $Alphanumeric.
// The $ has been scanned.
function lex_variable(mutable l: &Lexer) -> StateFn {
    if l.at_terminator() {
        return l.emit(ITEM_VARIABLE)
    }
    return lex_field_or_variable(l, ITEM_VARIABLE)
}

// lex_field_or_variable scans a field or variable: [.$]Alphanumeric.
// The . or $ has been scanned.
function lex_field_or_variable(mutable l: &Lexer, typ: ItemType) -> StateFn {
    if l.at_terminator() {
        if typ == ITEM_VARIABLE {
            return l.emit(ITEM_VARIABLE)
        }
        return l.emit(ITEM_DOT)
    }
    let mutable r: character = '\0'
    loop {
        r = l.next()
        if not is_alpha_numeric(r) {
            l.backup()
            break
        }
    }
    if not l.at_terminator() {
        return l.errorf("bad character %#U", r)
    }
    return l.emit(typ)
}

// Lexer.at_terminator reports whether the input is at valid termination character to
// appear after an identifier. Breaks .X.Y into two pieces. Also catches cases
// like "$x+2" not being acceptable without a space, in case we decide one
// day to implement arithmetic.
function (mutable l: &Lexer).at_terminator() -> boolean {
    let r = l.peek()
    if is_space(r) {
        return true
    }
    when r is {
        EOF | '.' | ',' | '|' | ':' | ')' | '(' => {
            return true
        }
    }
    return strings::has_prefix(l.input[l.pos..], l.right_delim)
}

// lex_char scans a character constant. The initial quote is already
// scanned. Syntax checking is done by the parser.
function lex_char(mutable l: &Lexer) -> StateFn {
    label 'loop:
    loop {
        when l.next() is {
            '\\' => {
                {
                    let r = l.next()
                    if r != EOF and r != '\n' {
                        break
                    }
                }
                {
                    return l.errorf("unterminated character constant")
                }
            }
            EOF | '\n' => {
                return l.errorf("unterminated character constant")
            }
            '\'' => {
                break 'loop
            }
        }
    }
    return l.emit(ITEM_CHAR_CONSTANT)
}

// lex_number scans a number: decimal, octal, hex, float, or imaginary. This
// isn't a perfect number scanner - for instance it accepts "." and "0x0.2"
// and "089" - but when it's wrong the input is invalid and the parser (via
// strconv) will notice.
function lex_number(mutable l: &Lexer) -> StateFn {
    if not l.scan_number() {
        return l.errorf("bad number syntax: %q", l.input[l.start..<l.pos])
    }
    {
        let sign = l.peek()
        if sign == '+' or sign == '-' {
            if not l.scan_number() or l.input[l.pos - 1] != 'i' {
                return l.errorf("bad number syntax: %q", l.input[l.start..<l.pos])
            }
            return l.emit(ITEM_COMPLEX)
        }
    }
    return l.emit(ITEM_NUMBER)
}

function (mutable l: &Lexer).scan_number() -> boolean {
    l.accept("+-")
    let mutable digits = "0123456789_"
    if l.accept("0") {
        if l.accept("xX") {
            digits = "0123456789abcdefABCDEF_"
        } else if l.accept("oO") {
            digits = "01234567_"
        } else if l.accept("bB") {
            digits = "01_"
        }
    }
    l.accept_run(digits)
    if l.accept(".") {
        l.accept_run(digits)
    }
    if digits.length() == 10 + 1 and l.accept("eE") {
        l.accept("+-")
        l.accept_run("0123456789_")
    }
    if digits.length() == 16 + 6 + 1 and l.accept("pP") {
        l.accept("+-")
        l.accept_run("0123456789_")
    }
    l.accept("i")
    if is_alpha_numeric(l.peek()) {
        l.next()
        return false
    }
    return true
}

// lex_quote scans a quoted string.
function lex_quote(mutable l: &Lexer) -> StateFn {
    label 'loop:
    loop {
        when l.next() is {
            '\\' => {
                {
                    let r = l.next()
                    if r != EOF and r != '\n' {
                        break
                    }
                }
                {
                    return l.errorf("unterminated quoted string")
                }
            }
            EOF | '\n' => {
                return l.errorf("unterminated quoted string")
            }
            '"' => {
                break 'loop
            }
        }
    }
    return l.emit(ITEM_STRING)
}

// lex_raw_quote scans a raw quoted string.
function lex_raw_quote(mutable l: &Lexer) -> StateFn {
    label 'loop:
    loop {
        when l.next() is {
            EOF => {
                return l.errorf("unterminated raw quoted string")
            }
            '`' => {
                break 'loop
            }
        }
    }
    return l.emit(ITEM_RAW_STRING)
}

// is_space reports whether r is a space character.
function is_space(r: character) -> boolean {
    return r == ' ' or r == '\t' or r == '\r' or r == '\n'
}

// is_alpha_numeric reports whether r is an alphabetic, digit, or underscore.
function is_alpha_numeric(r: character) -> boolean {
    return r == '_' or unicode::is_letter(r) or unicode::is_digit(r)
}

function has_left_trim_marker(s: string) -> boolean {
    return s.length() >= 2 and s[0] == TRIM_MARKER and is_space(s[1] as character)
}

function has_right_trim_marker(s: string) -> boolean {
    return s.length() >= 2 and is_space(s[0] as character) and s[1] == TRIM_MARKER
}

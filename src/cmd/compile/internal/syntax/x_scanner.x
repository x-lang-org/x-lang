// Copyright 2026 The X Language Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/syntax/x_scanner.x
module syntax

import fmt
import io
import strings
import unicode
import unicode.utf8

type XTok = uint

const XT_EOF: XTok = 0

const XT_NAME: XTok = 1

const XT_LIT: XTok = 2

const XT_LABEL: XTok = 3

const XT_OP: XTok = 4

const XT_ASSIGN_OP: XTok = 5

const XT_ASSIGN: XTok = 6

const XT_STAR: XTok = 7

const XT_TILDE: XTok = 8

const XT_AND: XTok = 9

const XT_AT: XTok = 10

const XT_LPAREN: XTok = 11

const XT_RPAREN: XTok = 12

const XT_LBRACK: XTok = 13

const XT_RBRACK: XTok = 14

const XT_LBRACE: XTok = 15

const XT_RBRACE: XTok = 16

const XT_COMMA: XTok = 17

const XT_SEMI: XTok = 18

const XT_COLON: XTok = 19

const XT_COLON_COLON: XTok = 20

const XT_DOT: XTok = 21

const XT_DOT_DOT: XTok = 22

const XT_RANGE: XTok = 23

const XT_DOTS: XTok = 24

const XT_ARROW: XTok = 25

const XT_FAT_ARROW: XTok = 26

// Keywords
const XT_ALIAS: XTok = 27

const XT_AND_KW: XTok = 28

const XT_AS: XTok = 29

const XT_BREAK: XTok = 30

const XT_CONCURRENTLY: XTok = 31

const XT_CONST: XTok = 32

const XT_CONTINUE: XTok = 33

const XT_DEFER: XTok = 34

const XT_ELSE: XTok = 35

const XT_EXPORT: XTok = 36

const XT_EXTENDS: XTok = 37

const XT_EXTERN: XTok = 38

const XT_FALSE: XTok = 39

const XT_FOR: XTok = 40

const XT_FUNCTION: XTok = 41

const XT_IF: XTok = 42

const XT_IMPORT: XTok = 43

const XT_IN: XTok = 44

const XT_INTERFACE: XTok = 45

const XT_IS: XTok = 46

const XT_JUMP: XTok = 47

const XT_LABEL_KW: XTok = 48

const XT_LET: XTok = 49

const XT_LOOP: XTok = 50

const XT_MODULE: XTok = 51

const XT_MUTABLE: XTok = 52

const XT_NIL: XTok = 53

const XT_NOT_KW: XTok = 54

const XT_OR_KW: XTok = 55

const XT_PRIVATE: XTok = 56

const XT_PUBLIC: XTok = 57

const XT_RACE: XTok = 58

const XT_RETURN: XTok = 59

const XT_STRUCT: XTok = 60

const XT_TRUE: XTok = 61

const XT_TYPE: XTok = 62

const XT_WAIT: XTok = 63

const XT_WHEN: XTok = 64

const XT_WHILE: XTok = 65

let x_keywords: {string: XTok} = {
    "alias": XT_ALIAS,
    "and": XT_AND_KW,
    "as": XT_AS,
    "break": XT_BREAK,
    "concurrently": XT_CONCURRENTLY,
    "const": XT_CONST,
    "continue": XT_CONTINUE,
    "defer": XT_DEFER,
    "else": XT_ELSE,
    "export": XT_EXPORT,
    "extends": XT_EXTENDS,
    "extern": XT_EXTERN,
    "false": XT_FALSE,
    "for": XT_FOR,
    "function": XT_FUNCTION,
    "if": XT_IF,
    "import": XT_IMPORT,
    "in": XT_IN,
    "interface": XT_INTERFACE,
    "is": XT_IS,
    "jump": XT_JUMP,
    "label": XT_LABEL_KW,
    "let": XT_LET,
    "loop": XT_LOOP,
    "module": XT_MODULE,
    "mutable": XT_MUTABLE,
    "nil": XT_NIL,
    "not": XT_NOT_KW,
    "or": XT_OR_KW,
    "private": XT_PRIVATE,
    "public": XT_PUBLIC,
    "race": XT_RACE,
    "return": XT_RETURN,
    "struct": XT_STRUCT,
    "true": XT_TRUE,
    "type": XT_TYPE,
    "wait": XT_WAIT,
    "when": XT_WHEN,
    "while": XT_WHILE,
}

export function (t: XTok).string() -> string {
    when t is {
        XT_EOF => {
            return "EOF"
        }
        XT_NAME => {
            return "identifier"
        }
        XT_LIT => {
            return "literal"
        }
        XT_LABEL => {
            return "label"
        }
        XT_OP => {
            return "operator"
        }
        XT_ASSIGN_OP => {
            return "assign-op"
        }
        XT_ASSIGN => {
            return "="
        }
        XT_STAR => {
            return "*"
        }
        XT_TILDE => {
            return "~"
        }
        XT_AND => {
            return "&"
        }
        XT_AT => {
            return "@"
        }
        XT_LPAREN => {
            return "("
        }
        XT_RPAREN => {
            return ")"
        }
        XT_LBRACK => {
            return "["
        }
        XT_RBRACK => {
            return "]"
        }
        XT_LBRACE => {
            return "{"
        }
        XT_RBRACE => {
            return "}"
        }
        XT_COMMA => {
            return ","
        }
        XT_SEMI => {
            return ";"
        }
        XT_COLON => {
            return ":"
        }
        XT_COLON_COLON => {
            return "::"
        }
        XT_DOT => {
            return "."
        }
        XT_DOT_DOT => {
            return ".."
        }
        XT_RANGE => {
            return "..<"
        }
        XT_DOTS => {
            return "..."
        }
        XT_ARROW => {
            return "->"
        }
        XT_FAT_ARROW => {
            return "=>"
        }
    }
    for (k, v) in x_keywords {
        if v == t {
            return k
        }
    }
    return fmt::sprintf("xTok(%d)", t as integer)
}

struct XScanner {
    source: Source,
    nlsemi: boolean,
    after_dot: boolean,
    dirh: (uint, uint, string, boolean) -> unit,
    line: uint,
    col: uint,
    blank: boolean,
    tok: XTok,
    lit: string,
    bad: boolean,
    kind: LitKind,
    op: Operator,
    prec: integer,
}

function (self_recv: &XScanner).error(msg: string) {
    self_recv.source.error(msg)
}

function (self_recv: &XScanner).fill() {
    self_recv.source.fill()
}

function (self_recv: &XScanner).nextch() {
    self_recv.source.nextch()
}

function (self_recv: &XScanner).pos() -> (uint, uint) {
    return self_recv.source.pos()
}

function (self_recv: &XScanner).rewind() {
    self_recv.source.rewind()
}

function (self_recv: &XScanner).segment() -> [byte] {
    return self_recv.source.segment()
}

function (self_recv: &XScanner).start() {
    self_recv.source.start()
}

function (self_recv: &XScanner).stop() {
    self_recv.source.stop()
}

function (mutable s: &XScanner).init(src: io::Reader, errh: (uint, uint, string) -> unit, dirh: (uint, uint, string, boolean) -> unit) {
    s.source.init(src, errh)
    s.dirh = dirh
    s.nlsemi = false
}

function (mutable s: &XScanner).errorf(format: string, args: [any]...) {
    s.source.error(fmt::sprintf(format, args...))
}

function normalize_octal_zero(lit: string) -> string {
    if not strings::contains(lit, "\\0") {
        return lit
    }
    let mutable b = strings::Builder {}
    b.grow(lit.length() + 4)
    {
        let mutable i = 0
        while i < lit.length() {
            if lit[i] == '\\' and i + 1 < lit.length() {
                if lit[i + 1] == '\\' {
                    b.write_string("\\\\")
                    i += 1
                    i += 1
                    continue
                }
                if lit[i + 1] == '0' {
                    if i + 2 >= lit.length() or lit[i + 2] < '0' or lit[i + 2] > '7' {
                        b.write_string("\\000")
                        i += 1
                        i += 1
                        continue
                    }
                }
            }
            b.write_byte(lit[i])
            i += 1
        }
    }
    return b.string()
}

function (mutable s: &XScanner).set_lit(kind: LitKind, ok: boolean) {
    s.nlsemi = true
    s.tok = XT_LIT
    let mutable lit = s.source.segment() as string
    if kind == RUNE_LIT or kind == STRING_LIT {
        lit = normalize_octal_zero(lit)
    }
    s.lit = lit
    s.bad = not ok
    s.kind = kind
}

// XScanner.peek_byte peeks the next unread byte in the source buffer without advancing,
// filling the buffer if needed. Returns -1 at EOF.
function (mutable s: &XScanner).peek_byte() -> integer {
    if s.source.r >= s.source.e {
        if s.source.ioerr != nil {
            return -1
        }
        s.source.fill()
        if s.source.r >= s.source.e {
            return -1
        }
    }
    return s.source.buf[s.source.r] as integer
}

function (mutable s: &XScanner).next() {
    let nlsemi = s.nlsemi
    let after_dot = s.after_dot
    s.nlsemi = false
    s.after_dot = false
    label 'redo:
    s.source.stop()
    let (start_line, start_col) = s.source.pos()
    while s.source.ch == ' ' or s.source.ch == '\t' or (s.source.ch == '\n' and not nlsemi) or s.source.ch == '\r' {
        s.source.nextch()
    }
    (s.line, s.col) = s.source.pos()
    s.blank = s.line > start_line or start_col == COLBASE
    s.source.start()
    if is_letter(s.source.ch) or (s.source.ch >= utf8::RUNE_SELF and s.at_ident_char(true)) {
        s.source.nextch()
        s.ident(after_dot)
        return
    }
    when s.source.ch is {
        -1 => {
            if nlsemi {
                s.lit = "EOF"
                s.tok = XT_SEMI
                return
            }
            s.tok = XT_EOF
        }
        '\n' => {
            s.source.nextch()
            s.lit = "newline"
            s.tok = XT_SEMI
        }
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
            s.number(false)
        }
        '"' => {
            s.std_string()
        }
        '`' => {
            s.raw_string()
        }
        '\'' => {
            s.char_or_label()
        }
        '@' => {
            s.source.nextch()
            s.tok = XT_AT
        }
        '(' => {
            s.source.nextch()
            s.tok = XT_LPAREN
        }
        '[' => {
            s.source.nextch()
            s.tok = XT_LBRACK
        }
        '{' => {
            s.source.nextch()
            s.tok = XT_LBRACE
        }
        ',' => {
            s.source.nextch()
            s.tok = XT_COMMA
        }
        ';' => {
            s.source.nextch()
            s.lit = "semicolon"
            s.tok = XT_SEMI
        }
        ')' => {
            s.source.nextch()
            s.nlsemi = true
            s.tok = XT_RPAREN
        }
        ']' => {
            s.source.nextch()
            s.nlsemi = true
            s.tok = XT_RBRACK
        }
        '}' => {
            s.source.nextch()
            s.nlsemi = true
            s.tok = XT_RBRACE
        }
        ':' => {
            s.source.nextch()
            if s.source.ch == ':' {
                s.source.nextch()
                s.after_dot = true
                s.tok = XT_COLON_COLON
                return
            }
            s.tok = XT_COLON
        }
        '.' => {
            s.source.nextch()
            if is_decimal(s.source.ch) {
                s.number(true)
                return
            }
            if s.source.ch == '.' {
                s.source.nextch()
                if s.source.ch == '<' {
                    s.source.nextch()
                    s.tok = XT_RANGE
                    return
                }
                if s.source.ch == '.' {
                    s.source.nextch()
                    s.nlsemi = true
                    s.tok = XT_DOTS
                    return
                }
                s.nlsemi = true
                s.tok = XT_DOT_DOT
                return
            }
            s.after_dot = true
            s.tok = XT_DOT
        }
        '+' => {
            s.source.nextch()
            (s.op, s.prec) = (ADD, PREC_ADD)
            if s.source.ch == '=' {
                s.source.nextch()
                s.tok = XT_ASSIGN_OP
                return
            }
            s.tok = XT_OP
        }
        '-' => {
            s.source.nextch()
            if s.source.ch == '>' {
                s.source.nextch()
                s.tok = XT_ARROW
                return
            }
            (s.op, s.prec) = (SUB, PREC_ADD)
            if s.source.ch == '=' {
                s.source.nextch()
                s.tok = XT_ASSIGN_OP
                return
            }
            s.tok = XT_OP
        }
        '*' => {
            s.source.nextch()
            (s.op, s.prec) = (MUL, PREC_MUL)
            if s.source.ch == '=' {
                s.source.nextch()
                s.tok = XT_ASSIGN_OP
                return
            }
            s.tok = XT_STAR
        }
        '/' => {
            s.source.nextch()
            if s.source.ch == '/' {
                s.source.nextch()
                s.line_comment()
                jump 'redo
            }
            if s.source.ch == '*' {
                s.source.nextch()
                s.full_comment()
                {
                    let (line, _) = s.source.pos()
                    if line > s.line and nlsemi {
                        s.lit = "newline"
                        s.tok = XT_SEMI
                        return
                    }
                }
                jump 'redo
            }
            (s.op, s.prec) = (DIV, PREC_MUL)
            if s.source.ch == '=' {
                s.source.nextch()
                s.tok = XT_ASSIGN_OP
                return
            }
            s.tok = XT_OP
        }
        '%' => {
            s.source.nextch()
            (s.op, s.prec) = (REM, PREC_MUL)
            if s.source.ch == '=' {
                s.source.nextch()
                s.tok = XT_ASSIGN_OP
                return
            }
            s.tok = XT_OP
        }
        '^' => {
            s.source.nextch()
            (s.op, s.prec) = (XOR, PREC_ADD)
            if s.source.ch == '=' {
                s.source.nextch()
                s.tok = XT_ASSIGN_OP
                return
            }
            s.tok = XT_OP
        }
        '<' => {
            s.source.nextch()
            if s.source.ch == '=' {
                s.source.nextch()
                (s.op, s.prec) = (LEQ, PREC_CMP)
                s.tok = XT_OP
                return
            }
            if s.source.ch == '<' {
                s.source.nextch()
                (s.op, s.prec) = (SHL, PREC_MUL)
                if s.source.ch == '=' {
                    s.source.nextch()
                    s.tok = XT_ASSIGN_OP
                    return
                }
                s.tok = XT_OP
                return
            }
            (s.op, s.prec) = (LSS, PREC_CMP)
            s.tok = XT_OP
        }
        '>' => {
            s.source.nextch()
            if s.source.ch == '=' {
                s.source.nextch()
                (s.op, s.prec) = (GEQ, PREC_CMP)
                s.tok = XT_OP
                return
            }
            if s.source.ch == '>' {
                s.source.nextch()
                (s.op, s.prec) = (SHR, PREC_MUL)
                if s.source.ch == '=' {
                    s.source.nextch()
                    s.tok = XT_ASSIGN_OP
                    return
                }
                s.tok = XT_OP
                return
            }
            (s.op, s.prec) = (GTR, PREC_CMP)
            s.tok = XT_OP
        }
        '=' => {
            s.source.nextch()
            if s.source.ch == '=' {
                s.source.nextch()
                (s.op, s.prec) = (EQL, PREC_CMP)
                s.tok = XT_OP
                return
            }
            if s.source.ch == '>' {
                s.source.nextch()
                s.tok = XT_FAT_ARROW
                return
            }
            s.tok = XT_ASSIGN
        }
        '!' => {
            s.source.nextch()
            if s.source.ch == '=' {
                s.source.nextch()
                (s.op, s.prec) = (NEQ, PREC_CMP)
                s.tok = XT_OP
                return
            }
            s.op = NOT
            s.tok = XT_OP
        }
        '~' => {
            s.source.nextch()
            s.op = XOR
            s.tok = XT_TILDE
        }
        '&' => {
            s.source.nextch()
            (s.op, s.prec) = (AND, PREC_MUL)
            if s.source.ch == '=' {
                s.source.nextch()
                s.tok = XT_ASSIGN_OP
                return
            }
            s.tok = XT_AND
        }
        '|' => {
            s.source.nextch()
            (s.op, s.prec) = (OR, PREC_ADD)
            if s.source.ch == '=' {
                s.source.nextch()
                s.tok = XT_ASSIGN_OP
                return
            }
            s.tok = XT_OP
        }
        _ => {
            s.errorf("unexpected character %#U", s.source.ch)
            s.source.nextch()
            jump 'redo
        }
    }
}

function (mutable s: &XScanner).at_ident_char(first: boolean) -> boolean {
    when {
        unicode::is_letter(s.source.ch) or s.source.ch == '_' => {
        }
        unicode::is_digit(s.source.ch) => {
            if first {
                return false
            }
        }
        s.source.ch >= utf8::RUNE_SELF => {
            if first {
                s.errorf("invalid identifier character %#U", s.source.ch)
            }
            return false
        }
        _ => {
            return false
        }
    }
    return true
}

function (mutable s: &XScanner).ident(after_dot: boolean) {
    while is_letter(s.source.ch) or is_decimal(s.source.ch) {
        s.source.nextch()
    }
    if s.source.ch >= utf8::RUNE_SELF {
        while s.at_ident_char(false) {
            s.source.nextch()
        }
    }
    let lit = s.source.segment() as string
    {
        let (kw, ok) = x_keywords[lit]
        if ok {
            s.tok = kw
            s.lit = lit
            if after_dot {
                s.nlsemi = true
                return
            }
            when kw is {
                XT_BREAK | XT_CONTINUE | XT_RETURN | XT_TRUE | XT_FALSE | XT_NIL | XT_ALIAS | XT_PUBLIC | XT_PRIVATE | XT_TYPE | XT_JUMP | XT_IN | XT_LABEL_KW | XT_WAIT | XT_RACE | XT_AS | XT_IS => {
                    s.nlsemi = true
                }
            }
            return
        }
    }
    s.nlsemi = true
    s.tok = XT_NAME
    s.lit = lit
}

// XScanner.char_or_label scans either a character literal `'x'` or a label `'outer` / `'l`.
function (mutable s: &XScanner).char_or_label() {
    s.source.nextch()
    if (is_letter(s.source.ch) or s.source.ch == '_') and s.peek_byte() != '\'' {
        s.source.nextch()
        while is_letter(s.source.ch) or is_decimal(s.source.ch) {
            s.source.nextch()
        }
        if s.source.ch != '\'' {
            let seg = s.source.segment() as string
            s.lit = strings::trim_prefix(seg, "'")
            s.tok = XT_LABEL
            s.nlsemi = true
            return
        }
        s.source.error("more than one character in char literal")
        s.source.nextch()
        s.set_lit(RUNE_LIT, false)
        return
    }
    let mutable ok = true
    let mutable n = 0
    loop {
        if s.source.ch == '\'' {
            if ok {
                if n == 0 {
                    s.source.error("empty rune literal or unescaped '")
                    ok = false
                } else if n != 1 {
                    s.source.error("more than one character in rune literal")
                    ok = false
                }
            }
            s.source.nextch()
            break
        }
        if s.source.ch == '\\' {
            s.source.nextch()
            if not s.escape('\'') {
                ok = false
            }
            n += 1
            continue
        }
        if s.source.ch == '\n' {
            if ok {
                s.source.error("newline in rune literal")
                ok = false
            }
            break
        }
        if s.source.ch < 0 {
            if ok {
                s.source.error("rune literal not terminated")
                ok = false
            }
            break
        }
        s.source.nextch()
        n += 1
    }
    s.set_lit(RUNE_LIT, ok)
}

function (mutable s: &XScanner).std_string() {
    let mutable ok = true
    s.source.nextch()
    loop {
        if s.source.ch == '"' {
            s.source.nextch()
            break
        }
        if s.source.ch == '\\' {
            s.source.nextch()
            if not s.escape('"') {
                ok = false
            }
            continue
        }
        if s.source.ch == '\n' {
            s.source.error("newline in string")
            ok = false
            break
        }
        if s.source.ch < 0 {
            s.source.error("string not terminated")
            ok = false
            break
        }
        s.source.nextch()
    }
    s.set_lit(STRING_LIT, ok)
}

function (mutable s: &XScanner).raw_string() {
    let mutable ok = true
    s.source.nextch()
    loop {
        if s.source.ch == '`' {
            s.source.nextch()
            break
        }
        if s.source.ch < 0 {
            s.source.error("raw string not terminated")
            ok = false
            break
        }
        s.source.nextch()
    }
    s.set_lit(STRING_LIT, ok)
}

function (mutable s: &XScanner).escape(quote: character) -> boolean {
    let mutable n: integer = 0
    let mutable base: uint32 = 0
    let mutable max: uint32 = 0
    when s.source.ch is {
        quote | 'a' | 'b' | 'f' | 'n' | 'r' | 't' | 'v' | '\\' => {
            s.source.nextch()
            return true
        }
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
            if s.source.ch == '0' {
                let nb = s.peek_byte()
                if nb < '0' or nb > '7' {
                    s.source.nextch()
                    return true
                }
            }
            (n, base, max) = (3, 8, 255)
        }
        'x' => {
            s.source.nextch()
            (n, base, max) = (2, 16, 255)
        }
        'u' => {
            s.source.nextch()
            (n, base, max) = (4, 16, unicode::MAX_RUNE)
        }
        'U' => {
            s.source.nextch()
            (n, base, max) = (8, 16, unicode::MAX_RUNE)
        }
        _ => {
            if s.source.ch < 0 {
                return true
            }
            s.source.error("unknown escape")
            return false
        }
    }
    let mutable x: uint32 = 0
    {
        let mutable i = n
        while i > 0 {
            if s.source.ch < 0 {
                return true
            }
            let mutable d = base
            if is_decimal(s.source.ch) {
                d = (s.source.ch as uint32) - '0'
            } else if 'a' <= lower(s.source.ch) and lower(s.source.ch) <= 'f' {
                d = (lower(s.source.ch) as uint32) - 'a' + 10
            }
            if d >= base {
                s.errorf("invalid character %q in %s escape", s.source.ch, ({uint32: string}) { 8: "octal", 16: "hexadecimal" }[base])
                return false
            }
            x = x * base + d
            s.source.nextch()
            i -= 1
        }
    }
    if x > max and base == 8 {
        s.errorf("octal escape value %d > 255", x)
        return false
    }
    if x > max or (0xD800 <= x and x < 0xE000) {
        s.source.error("escape is invalid Unicode code point")
        return false
    }
    return true
}

function (mutable s: &XScanner).number(mutable seen_point: boolean) {
    let mutable ok = true
    let mutable kind = INT_LIT
    let mutable base = 10
    let mutable prefix = 0 as character
    let mutable digsep = 0
    let mutable invalid = -1
    if not seen_point {
        if s.source.ch == '0' {
            s.source.nextch()
            when lower(s.source.ch) is {
                'x' => {
                    s.source.nextch()
                    (base, prefix) = (16, 'x')
                }
                'o' => {
                    s.source.nextch()
                    (base, prefix) = (8, 'o')
                }
                'b' => {
                    s.source.nextch()
                    (base, prefix) = (2, 'b')
                }
                _ => {
                    (base, prefix) = (8, '0')
                    digsep = 1
                }
            }
        }
        digsep |= s.digits(base, &invalid)
        if s.source.ch == '.' and s.peek_byte() != '.' {
            if prefix == 'o' or prefix == 'b' {
                s.errorf("invalid radix point in %s literal", prefix_name(prefix))
                ok = false
            }
            s.source.nextch()
            kind = FLOAT_LIT
            seen_point = true
        }
    }
    if seen_point {
        kind = FLOAT_LIT
        digsep |= s.digits(base, &invalid)
    }
    if digsep & 1 == 0 and ok {
        s.errorf("%s literal has no digits", prefix_name(prefix))
        ok = false
    }
    {
        let e = lower(s.source.ch)
        if e == 'e' or e == 'p' {
            if ok {
                when {
                    e == 'e' and prefix != 0 and prefix != '0' => {
                        s.errorf("%q exponent requires decimal mantissa", s.source.ch)
                        ok = false
                    }
                    e == 'p' and prefix != 'x' => {
                        s.errorf("%q exponent requires hexadecimal mantissa", s.source.ch)
                        ok = false
                    }
                }
            }
            s.source.nextch()
            kind = FLOAT_LIT
            if s.source.ch == '+' or s.source.ch == '-' {
                s.source.nextch()
            }
            let ds = s.digits(10, &invalid)
            digsep |= ds
            if ds & 1 == 0 and ok {
                s.source.error("exponent has no digits")
                ok = false
            }
        } else if prefix == 'x' and kind == FLOAT_LIT and ok {
            s.source.error("hexadecimal mantissa requires a 'p' exponent")
            ok = false
        }
    }
    if s.source.ch == 'i' {
        kind = IMAG_LIT
        s.source.nextch()
    }
    if kind == INT_LIT and prefix == '0' and ok and invalid >= 0 {
        s.errorf("invalid digit %q in octal literal", s.source.segment()[invalid])
        ok = false
    }
    if digsep & 2 != 0 and ok {
        {
            let i = invalid_sep(s.source.segment() as string)
            if i >= 0 {
                s.source.error("'_' must separate successive digits")
                ok = false
            }
        }
    }
    s.set_lit(kind, ok)
}

function prefix_name(prefix: character) -> string {
    when prefix is {
        'x' => {
            return "hexadecimal"
        }
        'o' | '0' => {
            return "octal"
        }
        'b' => {
            return "binary"
        }
        _ => {
            return "decimal"
        }
    }
}

function (mutable s: &XScanner).digits(base: integer, mutable invalid: &integer) -> integer {
    let mutable digsep: integer = 0
    if base <= 10 {
        let max = ('0' + base) as character
        while is_decimal(s.source.ch) or s.source.ch == '_' {
            let mutable ds = 1
            if s.source.ch == '_' {
                ds = 2
            } else if s.source.ch >= max and *invalid < 0 {
                let (_, col) = s.source.pos()
                *invalid = (col - s.col) as integer
            }
            digsep |= ds
            s.source.nextch()
        }
    } else {
        while is_hex(s.source.ch) or s.source.ch == '_' {
            let mutable ds = 1
            if s.source.ch == '_' {
                ds = 2
            }
            digsep |= ds
            s.source.nextch()
        }
    }
    return digsep
}

function (mutable s: &XScanner).line_comment() {
    s.source.stop()
    s.source.start()
    while s.source.ch >= 0 and s.source.ch != '\n' {
        s.source.nextch()
    }
    if s.dirh == nil {
        return
    }
    let raw = s.source.segment() as string
    let trimmed = strings::trim_space(raw)
    if strings::has_prefix(trimmed, "x:") {
        s.dirh(s.line, s.col + 2, "go:" + trimmed[2..], s.blank)
    } else if strings::has_prefix(trimmed, "go:") {
        s.dirh(s.line, s.col + 2, trimmed, s.blank)
    }
}

function (mutable s: &XScanner).full_comment() {
    while s.source.ch >= 0 {
        while s.source.ch == '*' {
            s.source.nextch()
            if s.source.ch == '/' {
                s.source.nextch()
                return
            }
        }
        s.source.nextch()
    }
    s.source.error("comment not terminated")
}

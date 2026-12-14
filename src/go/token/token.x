// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package token defines constants representing the lexical tokens of the Go
// programming language and basic operations on tokens (printing, predicates).

// Translated from go1.27.5 src/go/token/token.go
module token

import strconv
import unicode
import unicode.utf8

// Token is the set of lexical tokens of the Go programming language.
export type Token = integer

// Special tokens
export const ILLEGAL: Token = 0

export const EOF: Token = 1

export const COMMENT: Token = 2

const LITERAL_BEG: Token = 3

// Identifiers and basic type literals
// (these tokens stand for classes of literals)
export const IDENT: Token = 4

export const INT: Token = 5

export const FLOAT: Token = 6

export const IMAG: Token = 7

export const CHAR: Token = 8

export const STRING: Token = 9

const LITERAL_END: Token = 10

const OPERATOR_BEG: Token = 11

// Operators and delimiters
export const ADD: Token = 12

export const SUB: Token = 13

export const MUL: Token = 14

export const QUO: Token = 15

export const REM: Token = 16

export const AND: Token = 17

export const OR: Token = 18

export const XOR: Token = 19

export const SHL: Token = 20

export const SHR: Token = 21

export const AND_NOT: Token = 22

export const ADD_ASSIGN: Token = 23

export const SUB_ASSIGN: Token = 24

export const MUL_ASSIGN: Token = 25

export const QUO_ASSIGN: Token = 26

export const REM_ASSIGN: Token = 27

export const AND_ASSIGN: Token = 28

export const OR_ASSIGN: Token = 29

export const XOR_ASSIGN: Token = 30

export const SHL_ASSIGN: Token = 31

export const SHR_ASSIGN: Token = 32

export const AND_NOT_ASSIGN: Token = 33

export const LAND: Token = 34

export const LOR: Token = 35

export const ARROW: Token = 36

export const INC: Token = 37

export const DEC: Token = 38

export const EQL: Token = 39

export const LSS: Token = 40

export const GTR: Token = 41

export const ASSIGN: Token = 42

export const NOT: Token = 43

export const NEQ: Token = 44

export const LEQ: Token = 45

export const GEQ: Token = 46

export const DEFINE: Token = 47

export const ELLIPSIS: Token = 48

export const LPAREN: Token = 49

export const LBRACK: Token = 50

export const LBRACE: Token = 51

export const COMMA: Token = 52

export const PERIOD: Token = 53

export const RPAREN: Token = 54

export const RBRACK: Token = 55

export const RBRACE: Token = 56

export const SEMICOLON: Token = 57

export const COLON: Token = 58

const OPERATOR_END: Token = 59

const KEYWORD_BEG: Token = 60

// Keywords
export const BREAK: Token = 61

export const CASE: Token = 62

export const CHAN: Token = 63

export const CONST: Token = 64

export const CONTINUE: Token = 65

export const DEFAULT: Token = 66

export const DEFER: Token = 67

export const ELSE: Token = 68

export const FALLTHROUGH: Token = 69

export const FOR: Token = 70

export const FUNC: Token = 71

export const GO: Token = 72

export const GOTO: Token = 73

export const IF: Token = 74

export const IMPORT: Token = 75

export const INTERFACE: Token = 76

export const MAP: Token = 77

export const PACKAGE: Token = 78

export const RANGE: Token = 79

export const RETURN: Token = 80

export const SELECT: Token = 81

export const STRUCT: Token = 82

export const SWITCH: Token = 83

export const TYPE: Token = 84

export const VAR: Token = 85

const KEYWORD_END: Token = 86

const ADDITIONAL_BEG: Token = 87

// additional tokens, handled in an ad-hoc manner
export const TILDE: Token = 88

const ADDITIONAL_END: Token = 89

let tokens: [string; 89] = [
    "ILLEGAL", "EOF", "COMMENT", "", "IDENT", "INT", "FLOAT", "IMAG", "CHAR", "STRING", "", "",
    "+", "-", "*", "/", "%", "&", "|", "^", "<<", ">>", "&^", "+=", "-=", "*=", "/=", "%=",
    "&=", "|=", "^=", "<<=", ">>=", "&^=", "&&", "||", "<-", "++", "--", "==", "<", ">", "=",
    "!", "!=", "<=", ">=", ":=", "...", "(", "[", "{", ",", ".", ")", "]", "}", ";", ":", "",
    "", "break", "case", "chan", "const", "continue", "default", "defer", "else",
    "fallthrough", "for", "func", "go", "goto", "if", "import", "interface", "map", "package",
    "range", "return", "select", "struct", "switch", "type", "var", "", "", "~"
]

// Token.string returns the string corresponding to the token tok.
// For operators, delimiters, and keywords the string is the actual
// token character sequence (e.g., for the token `ADD`, the string is
// "+"). For all other tokens the string corresponds to the token
// constant name (e.g. for the token `IDENT`, the string is "IDENT").
export function (tok: Token).string() -> string {
    let mutable s = ""
    if 0 <= tok and tok < tokens.length() as Token {
        s = tokens[tok]
    }
    if s == "" {
        s = "token(" + strconv::itoa(tok as integer) + ")"
    }
    return s
}

export const LOWEST_PREC = 0

export const UNARY_PREC = 6

export const HIGHEST_PREC = 7

// Token.precedence returns the operator precedence of the binary
// operator op. If op is not a binary operator, the result
// is LowestPrecedence.
export function (op: Token).precedence() -> integer {
    when op is {
        LOR => {
            return 1
        }
        LAND => {
            return 2
        }
        EQL | NEQ | LSS | LEQ | GTR | GEQ => {
            return 3
        }
        ADD | SUB | OR | XOR => {
            return 4
        }
        MUL | QUO | REM | SHL | SHR | AND | AND_NOT => {
            return 5
        }
    }
    return LOWEST_PREC
}

let mutable keywords: {string: Token} = nil

function init() {
    keywords = ({string: Token})::with_capacity(KEYWORD_END - (KEYWORD_BEG + 1))
    {
        let mutable i = KEYWORD_BEG + 1
        while i < KEYWORD_END {
            keywords[tokens[i]] = i
            i += 1
        }
    }
}

// lookup maps an identifier to its keyword token or `IDENT` (if not a keyword).
export function lookup(ident: string) -> Token {
    {
        let (tok, is_keyword) = keywords[ident]
        if is_keyword {
            return tok
        }
    }
    return IDENT
}

// Token.is_literal returns true for tokens corresponding to identifiers
// and basic type literals; it returns false otherwise.
export function (tok: Token).is_literal() -> boolean {
    return LITERAL_BEG < tok and tok < LITERAL_END
}

// Token.is_operator returns true for tokens corresponding to operators and
// delimiters; it returns false otherwise.
export function (tok: Token).is_operator() -> boolean {
    return (OPERATOR_BEG < tok and tok < OPERATOR_END) or tok == TILDE
}

// Token.is_keyword returns true for tokens corresponding to keywords;
// it returns false otherwise.
export function (tok: Token).is_keyword() -> boolean {
    return KEYWORD_BEG < tok and tok < KEYWORD_END
}

// is_exported reports whether name starts with an upper-case letter.
export function is_exported(name: string) -> boolean {
    let (ch, _) = utf8::decode_rune_in_string(name)
    return unicode::is_upper(ch)
}

// is_keyword reports whether name is a Go keyword, such as "func" or "return".
export function is_keyword(name: string) -> boolean {
    let (_, ok) = keywords[name]
    return ok
}

// is_identifier reports whether name is a Go identifier, that is, a non-empty
// string made up of letters, digits, and underscores, where the first character
// is not a digit. Keywords are not identifiers.
export function is_identifier(name: string) -> boolean {
    if name == "" or is_keyword(name) {
        return false
    }
    for (i, c) in name {
        if not unicode::is_letter(c) and c != '_' and (i == 0 or not unicode::is_digit(c)) {
            return false
        }
    }
    return true
}

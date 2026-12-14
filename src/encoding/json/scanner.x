// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/scanner.go
module json

import strconv
import sync

// valid reports whether data is a valid JSON encoding.
export function valid(data: [byte]) -> boolean {
    let scan = new_scanner()
    defer free_scanner(scan)
    return check_valid(data, scan) == nil
}

// check_valid verifies that data is valid JSON-encoded data.
// scan is passed in for use by checkValid to avoid an allocation.
// checkValid returns nil or a SyntaxError.
function check_valid(data: [byte], mutable scan: &Scanner) -> Error {
    scan.reset()
    for c in data {
        scan.bytes += 1
        if scan.step(scan, c) == SCAN_ERROR {
            return scan.err
        }
    }
    if scan.eof() == SCAN_ERROR {
        return scan.err
    }
    return nil
}

// A SyntaxError is a description of a JSON syntax error.
// [Unmarshal] will return a SyntaxError if the JSON can't be parsed.
export struct SyntaxError {
    msg: string,
    export offset: int64,
}

export function (e: &SyntaxError).error() -> string {
    return e.msg
}

// A scanner is a JSON scanning state machine.
// Callers call scan.reset and then pass bytes in one at a time
// by calling scan.step(&scan, c) for each byte.
// The return value, referred to as an opcode, tells the
// caller about significant parsing events like beginning
// and ending literals, objects, and arrays, so that the
// caller can follow along if it wishes.
// The return value scanEnd indicates that a single top-level
// JSON value has been completed, *before* the byte that
// just got passed in.  (The indication must be delayed in order
// to recognize the end of numbers: is 123 a whole value or
// the beginning of 12345e+6?).
struct Scanner {
    step: (&Scanner, byte) -> integer,
    end_top: boolean,
    parse_state: [integer],
    err: Error,
    bytes: int64,
}

let scanner_pool = sync::Pool { new: function() -> any {
    return &Scanner {}
} }

function new_scanner() -> &Scanner {
    let mutable scan = assert_as<&Scanner>(scanner_pool.get())
    scan.bytes = 0
    scan.reset()
    return scan
}

function free_scanner(mutable scan: &Scanner) {
    if scan.parse_state.length() > 1024 {
        scan.parse_state = nil
    }
    scanner_pool.put(scan)
}

// Continue.
const SCAN_CONTINUE = 0

const SCAN_BEGIN_LITERAL = 1

const SCAN_BEGIN_OBJECT = 2

const SCAN_OBJECT_KEY = 3

const SCAN_OBJECT_VALUE = 4

const SCAN_END_OBJECT = 5

const SCAN_BEGIN_ARRAY = 6

const SCAN_ARRAY_VALUE = 7

const SCAN_END_ARRAY = 8

const SCAN_SKIP_SPACE = 9

// Stop.
const SCAN_END = 10

const SCAN_ERROR = 11

const PARSE_OBJECT_KEY = 0

const PARSE_OBJECT_VALUE = 1

const PARSE_ARRAY_VALUE = 2

// This limits the max nesting depth to prevent stack overflow.
// This is permitted by https://tools.ietf.org/html/rfc7159#section-9
const MAX_NESTING_DEPTH = 10000

// Scanner.reset prepares the scanner for use.
// It must be called before calling s.step.
function (mutable s: &Scanner).reset() {
    s.step = state_begin_value
    s.parse_state = s.parse_state[0..<0]
    s.err = nil
    s.end_top = false
}

// Scanner.eof tells the scanner that the end of input has been reached.
// It returns a scan status just as s.step does.
function (mutable s: &Scanner).eof() -> integer {
    if s.err != nil {
        return SCAN_ERROR
    }
    if s.end_top {
        return SCAN_END
    }
    s.step(s, ' ')
    if s.end_top {
        return SCAN_END
    }
    if s.err == nil {
        s.err = &SyntaxError { msg: "unexpected end of JSON input", offset: s.bytes }
    }
    return SCAN_ERROR
}

// Scanner.push_parse_state pushes a new parse state newParseState onto the parse stack.
// an error state is returned if maxNestingDepth was exceeded, otherwise successState is returned.
function (mutable s: &Scanner).push_parse_state(c: byte, new_parse_state: integer, success_state: integer) -> integer {
    s.parse_state = s.parse_state.appending(new_parse_state)
    if s.parse_state.length() <= MAX_NESTING_DEPTH {
        return success_state
    }
    return s.error(c, "exceeded max depth")
}

// Scanner.pop_parse_state pops a parse state (already obtained) off the stack
// and updates s.step accordingly.
function (mutable s: &Scanner).pop_parse_state() {
    let n = s.parse_state.length() - 1
    s.parse_state = s.parse_state[0..<n]
    if n == 0 {
        s.step = state_end_top
        s.end_top = true
    } else {
        s.step = state_end_value
    }
}

function is_space(c: byte) -> boolean {
    return c <= ' ' and (c == ' ' or c == '\t' or c == '\r' or c == '\n')
}

// state_begin_value_or_empty is the state after reading `[`.
function state_begin_value_or_empty(s: &Scanner, c: byte) -> integer {
    if is_space(c) {
        return SCAN_SKIP_SPACE
    }
    if c == ']' {
        return state_end_value(s, c)
    }
    return state_begin_value(s, c)
}

// state_begin_value is the state at the beginning of the input.
function state_begin_value(mutable s: &Scanner, c: byte) -> integer {
    if is_space(c) {
        return SCAN_SKIP_SPACE
    }
    when c is {
        '{' => {
            s.step = state_begin_string_or_empty
            return s.push_parse_state(c, PARSE_OBJECT_KEY, SCAN_BEGIN_OBJECT)
        }
        '[' => {
            s.step = state_begin_value_or_empty
            return s.push_parse_state(c, PARSE_ARRAY_VALUE, SCAN_BEGIN_ARRAY)
        }
        '"' => {
            s.step = state_in_string
            return SCAN_BEGIN_LITERAL
        }
        '-' => {
            s.step = state_neg
            return SCAN_BEGIN_LITERAL
        }
        '0' => {
            s.step = state0
            return SCAN_BEGIN_LITERAL
        }
        't' => {
            s.step = state_t
            return SCAN_BEGIN_LITERAL
        }
        'f' => {
            s.step = state_f
            return SCAN_BEGIN_LITERAL
        }
        'n' => {
            s.step = state_n
            return SCAN_BEGIN_LITERAL
        }
    }
    if '1' <= c and c <= '9' {
        s.step = state1
        return SCAN_BEGIN_LITERAL
    }
    return s.error(c, "looking for beginning of value")
}

// state_begin_string_or_empty is the state after reading `{`.
function state_begin_string_or_empty(mutable s: &Scanner, c: byte) -> integer {
    if is_space(c) {
        return SCAN_SKIP_SPACE
    }
    if c == '}' {
        let n = s.parse_state.length()
        s.parse_state[n - 1] = PARSE_OBJECT_VALUE
        return state_end_value(s, c)
    }
    return state_begin_string(s, c)
}

// state_begin_string is the state after reading `{"key": value,`.
function state_begin_string(mutable s: &Scanner, c: byte) -> integer {
    if is_space(c) {
        return SCAN_SKIP_SPACE
    }
    if c == '"' {
        s.step = state_in_string
        return SCAN_BEGIN_LITERAL
    }
    return s.error(c, "looking for beginning of object key string")
}

// state_end_value is the state after completing a value,
// such as after reading `{}` or `true` or `["x"`.
function state_end_value(mutable s: &Scanner, c: byte) -> integer {
    let n = s.parse_state.length()
    if n == 0 {
        s.step = state_end_top
        s.end_top = true
        return state_end_top(s, c)
    }
    if is_space(c) {
        s.step = state_end_value
        return SCAN_SKIP_SPACE
    }
    let ps = s.parse_state[n - 1]
    when ps is {
        PARSE_OBJECT_KEY => {
            if c == ':' {
                s.parse_state[n - 1] = PARSE_OBJECT_VALUE
                s.step = state_begin_value
                return SCAN_OBJECT_KEY
            }
            return s.error(c, "after object key")
        }
        PARSE_OBJECT_VALUE => {
            if c == ',' {
                s.parse_state[n - 1] = PARSE_OBJECT_KEY
                s.step = state_begin_string
                return SCAN_OBJECT_VALUE
            }
            if c == '}' {
                s.pop_parse_state()
                return SCAN_END_OBJECT
            }
            return s.error(c, "after object key:value pair")
        }
        PARSE_ARRAY_VALUE => {
            if c == ',' {
                s.step = state_begin_value
                return SCAN_ARRAY_VALUE
            }
            if c == ']' {
                s.pop_parse_state()
                return SCAN_END_ARRAY
            }
            return s.error(c, "after array element")
        }
    }
    return s.error(c, "")
}

// state_end_top is the state after finishing the top-level value,
// such as after reading `{}` or `[1,2,3]`.
// Only space characters should be seen now.
function state_end_top(mutable s: &Scanner, c: byte) -> integer {
    if not is_space(c) {
        s.error(c, "after top-level value")
    }
    return SCAN_END
}

// state_in_string is the state after reading `"`.
function state_in_string(mutable s: &Scanner, c: byte) -> integer {
    if c == '"' {
        s.step = state_end_value
        return SCAN_CONTINUE
    }
    if c == '\\' {
        s.step = state_in_string_esc
        return SCAN_CONTINUE
    }
    if c < 0x20 {
        return s.error(c, "in string literal")
    }
    return SCAN_CONTINUE
}

// state_in_string_esc is the state after reading `"\` during a quoted string.
function state_in_string_esc(mutable s: &Scanner, c: byte) -> integer {
    when c is {
        'b' | 'f' | 'n' | 'r' | 't' | '\\' | '/' | '"' => {
            s.step = state_in_string
            return SCAN_CONTINUE
        }
        'u' => {
            s.step = state_in_string_esc_u
            return SCAN_CONTINUE
        }
    }
    return s.error(c, "in string escape code")
}

// state_in_string_esc_u is the state after reading `"\u` during a quoted string.
function state_in_string_esc_u(mutable s: &Scanner, c: byte) -> integer {
    if ('0' <= c and c <= '9') or ('a' <= c and c <= 'f') or ('A' <= c and c <= 'F') {
        s.step = state_in_string_esc_u1
        return SCAN_CONTINUE
    }
    return s.error(c, "in \\u hexadecimal character escape")
}

// state_in_string_esc_u1 is the state after reading `"\u1` during a quoted string.
function state_in_string_esc_u1(mutable s: &Scanner, c: byte) -> integer {
    if ('0' <= c and c <= '9') or ('a' <= c and c <= 'f') or ('A' <= c and c <= 'F') {
        s.step = state_in_string_esc_u12
        return SCAN_CONTINUE
    }
    return s.error(c, "in \\u hexadecimal character escape")
}

// state_in_string_esc_u12 is the state after reading `"\u12` during a quoted string.
function state_in_string_esc_u12(mutable s: &Scanner, c: byte) -> integer {
    if ('0' <= c and c <= '9') or ('a' <= c and c <= 'f') or ('A' <= c and c <= 'F') {
        s.step = state_in_string_esc_u123
        return SCAN_CONTINUE
    }
    return s.error(c, "in \\u hexadecimal character escape")
}

// state_in_string_esc_u123 is the state after reading `"\u123` during a quoted string.
function state_in_string_esc_u123(mutable s: &Scanner, c: byte) -> integer {
    if ('0' <= c and c <= '9') or ('a' <= c and c <= 'f') or ('A' <= c and c <= 'F') {
        s.step = state_in_string
        return SCAN_CONTINUE
    }
    return s.error(c, "in \\u hexadecimal character escape")
}

// state_neg is the state after reading `-` during a number.
function state_neg(mutable s: &Scanner, c: byte) -> integer {
    if c == '0' {
        s.step = state0
        return SCAN_CONTINUE
    }
    if '1' <= c and c <= '9' {
        s.step = state1
        return SCAN_CONTINUE
    }
    return s.error(c, "in numeric literal")
}

// state1 is the state after reading a non-zero integer during a number,
// such as after reading `1` or `100` but not `0`.
function state1(mutable s: &Scanner, c: byte) -> integer {
    if '0' <= c and c <= '9' {
        s.step = state1
        return SCAN_CONTINUE
    }
    return state0(s, c)
}

// state0 is the state after reading `0` during a number.
function state0(mutable s: &Scanner, c: byte) -> integer {
    if c == '.' {
        s.step = state_dot
        return SCAN_CONTINUE
    }
    if c == 'e' or c == 'E' {
        s.step = state_e
        return SCAN_CONTINUE
    }
    return state_end_value(s, c)
}

// state_dot is the state after reading the integer and decimal point in a number,
// such as after reading `1.`.
function state_dot(mutable s: &Scanner, c: byte) -> integer {
    if '0' <= c and c <= '9' {
        s.step = state_dot0
        return SCAN_CONTINUE
    }
    return s.error(c, "after decimal point in numeric literal")
}

// state_dot0 is the state after reading the integer, decimal point, and subsequent
// digits of a number, such as after reading `3.14`.
function state_dot0(mutable s: &Scanner, c: byte) -> integer {
    if '0' <= c and c <= '9' {
        return SCAN_CONTINUE
    }
    if c == 'e' or c == 'E' {
        s.step = state_e
        return SCAN_CONTINUE
    }
    return state_end_value(s, c)
}

// state_e is the state after reading the mantissa and e in a number,
// such as after reading `314e` or `0.314e`.
function state_e(mutable s: &Scanner, c: byte) -> integer {
    if c == '+' or c == '-' {
        s.step = state_e_sign
        return SCAN_CONTINUE
    }
    return state_e_sign(s, c)
}

// state_e_sign is the state after reading the mantissa, e, and sign in a number,
// such as after reading `314e-` or `0.314e+`.
function state_e_sign(mutable s: &Scanner, c: byte) -> integer {
    if '0' <= c and c <= '9' {
        s.step = state_e0
        return SCAN_CONTINUE
    }
    return s.error(c, "in exponent of numeric literal")
}

// state_e0 is the state after reading the mantissa, e, optional sign,
// and at least one digit of the exponent in a number,
// such as after reading `314e-2` or `0.314e+1` or `3.14e0`.
function state_e0(s: &Scanner, c: byte) -> integer {
    if '0' <= c and c <= '9' {
        return SCAN_CONTINUE
    }
    return state_end_value(s, c)
}

// state_t is the state after reading `t`.
function state_t(mutable s: &Scanner, c: byte) -> integer {
    if c == 'r' {
        s.step = state_tr
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal true (expecting 'r')")
}

// state_tr is the state after reading `tr`.
function state_tr(mutable s: &Scanner, c: byte) -> integer {
    if c == 'u' {
        s.step = state_tru
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal true (expecting 'u')")
}

// state_tru is the state after reading `tru`.
function state_tru(mutable s: &Scanner, c: byte) -> integer {
    if c == 'e' {
        s.step = state_end_value
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal true (expecting 'e')")
}

// state_f is the state after reading `f`.
function state_f(mutable s: &Scanner, c: byte) -> integer {
    if c == 'a' {
        s.step = state_fa
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal false (expecting 'a')")
}

// state_fa is the state after reading `fa`.
function state_fa(mutable s: &Scanner, c: byte) -> integer {
    if c == 'l' {
        s.step = state_fal
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal false (expecting 'l')")
}

// state_fal is the state after reading `fal`.
function state_fal(mutable s: &Scanner, c: byte) -> integer {
    if c == 's' {
        s.step = state_fals
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal false (expecting 's')")
}

// state_fals is the state after reading `fals`.
function state_fals(mutable s: &Scanner, c: byte) -> integer {
    if c == 'e' {
        s.step = state_end_value
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal false (expecting 'e')")
}

// state_n is the state after reading `n`.
function state_n(mutable s: &Scanner, c: byte) -> integer {
    if c == 'u' {
        s.step = state_nu
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal null (expecting 'u')")
}

// state_nu is the state after reading `nu`.
function state_nu(mutable s: &Scanner, c: byte) -> integer {
    if c == 'l' {
        s.step = state_nul
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal null (expecting 'l')")
}

// state_nul is the state after reading `nul`.
function state_nul(mutable s: &Scanner, c: byte) -> integer {
    if c == 'l' {
        s.step = state_end_value
        return SCAN_CONTINUE
    }
    return s.error(c, "in literal null (expecting 'l')")
}

// state_error is the state after reaching a syntax error,
// such as after reading `[1}` or `5.1.2`.
function state_error(s: &Scanner, c: byte) -> integer {
    return SCAN_ERROR
}

// Scanner.error records an error and switches to the error state.
function (mutable s: &Scanner).error(c: byte, context: string) -> integer {
    s.step = state_error
    s.err = &SyntaxError { msg: "invalid character " + quote_char(c) + " " + context, offset: s.bytes }
    return SCAN_ERROR
}

// quote_char formats c as a quoted character literal.
function quote_char(c: byte) -> string {
    if c == '\'' {
        return "'\\''"
    }
    if c == '"' {
        return "'\"'"
    }
    let s = strconv::quote(c as string)
    return "'" + s[1..<s.length() - 1] + "'"
}

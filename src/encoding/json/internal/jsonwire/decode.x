// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.jsonv2

// X 0.0.3 — src/encoding/json/internal/jsonwire/decode.x
module jsonwire

import io
import math
import slices
import strconv
import unicode.utf16
import unicode.utf8

export type ValueFlags = uint

const STRING_NON_VERBATIM: ValueFlags = 1

const STRING_NON_CANONICAL: ValueFlags = 2

export function (mutable f: &ValueFlags).join(f2: ValueFlags) {
    *f |= f2
}

export function (f: ValueFlags).is_verbatim() -> boolean {
    return f & STRING_NON_VERBATIM == 0
}

export function (f: ValueFlags).is_canonical() -> boolean {
    return f & STRING_NON_CANONICAL == 0
}

// consume_whitespace consumes leading JSON whitespace per RFC 7159, section 2.
export function consume_whitespace(b: [byte]) -> integer {
    let mutable n: integer = 0
    while b.length() > n and (b[n] == ' ' or b[n] == '\t' or b[n] == '\r' or b[n] == '\n') {
        n += 1
    }
    return n
}

// consume_null consumes the next JSON null literal per RFC 7159, section 3.
// It returns 0 if it is invalid, in which case ConsumeLiteral should be used.
export function consume_null(b: [byte]) -> integer {
    // NOTE: The arguments and logic are kept simple to keep this inlinable.
    const LITERAL = "null"
    if b.length() >= LITERAL.length() and b[..<LITERAL.length()] as string == LITERAL {
        return LITERAL.length()
    }
    return 0
}

// consume_false consumes the next JSON false literal per RFC 7159, section 3.
// It returns 0 if it is invalid, in which case ConsumeLiteral should be used.
export function consume_false(b: [byte]) -> integer {
    // NOTE: The arguments and logic are kept simple to keep this inlinable.
    const LITERAL = "false"
    if b.length() >= LITERAL.length() and b[..<LITERAL.length()] as string == LITERAL {
        return LITERAL.length()
    }
    return 0
}

// consume_true consumes the next JSON true literal per RFC 7159, section 3.
// It returns 0 if it is invalid, in which case ConsumeLiteral should be used.
export function consume_true(b: [byte]) -> integer {
    // NOTE: The arguments and logic are kept simple to keep this inlinable.
    const LITERAL = "true"
    if b.length() >= LITERAL.length() and b[..<LITERAL.length()] as string == LITERAL {
        return LITERAL.length()
    }
    return 0
}

// consume_literal consumes the next JSON literal per RFC 7159, section 3.
// If the input appears truncated, it returns io.ErrUnexpectedEOF.
export function consume_literal(b: [byte], lit: string) -> (integer, Error) {
    {
        let mutable i = 0
        while i < b.length() and i < lit.length() {
            if b[i] != lit[i] {
                return (i, new_invalid_character_error(b[i..], "in literal " + lit + " (expecting " + strconv::quote_rune(lit[i] as character) + ")"))
            }
            i += 1
        }
    }
    if b.length() < lit.length() {
        return (b.length(), io::err_unexpected_eof)
    }
    return (lit.length(), nil)
}

// consume_simple_string consumes the next JSON string per RFC 7159, section 7
// but is limited to the grammar for an ASCII string without escape sequences.
// It returns 0 if it is invalid or more complicated than a simple string,
// in which case `consume_string` should be called.
// It rejects '<', '>', and '&' for compatibility reasons since these were
// always escaped in the v1 implementation. Thus, if this function reports
// non-zero then we know that the string would be encoded the same way
// under both v1 or v2 escape semantics.
export function consume_simple_string(b: [byte]) -> integer {
    let mutable n: integer = 0
    if b.length() > 0 and b[0] == '"' {
        n += 1
        while b.length() > n and b[n] < utf8::RUNE_SELF and escape_ascii[b[n]] == 0 {
            n += 1
        }
        if b.length() as uint > n as uint and b[n] == '"' {
            n += 1
            return n
        }
    }
    return 0
}

// consume_string consumes the next JSON string per RFC 7159, section 7.
// If validateUTF8 is false, then this allows the presence of invalid UTF-8
// characters within the string itself.
// It reports the number of bytes consumed and whether an error was encountered.
// If the input appears truncated, it returns io.ErrUnexpectedEOF.
export function consume_string(flags: &ValueFlags, b: [byte], validate_utf8: boolean) -> (integer, Error) {
    return consume_string_resumable(flags, b, 0, validate_utf8)
}

// consume_string_resumable is identical to `consume_string` but supports resuming
// from a previous call that returned io.ErrUnexpectedEOF.
export function consume_string_resumable(mutable flags: &ValueFlags, b: [byte], mutable resume_offset: integer, validate_utf8: boolean) -> (integer, Error) {
    let mutable n: integer = 0
    when {
        resume_offset > 0 => {
            n = resume_offset
        }
        (b.length() as uint) == 0 => {
            return (n, io::err_unexpected_eof)
        }
        b[0] == '"' => {
            n += 1
        }
        _ => {
            return (n, new_invalid_character_error(b[n..], "at start of string (expecting '\"')"))
        }
    }
    while b.length() as uint > n as uint {
        let no_escape = function(c: byte) -> boolean {
            return c < utf8::RUNE_SELF and ' ' <= c and c != '\\' and c != '"'
        }
        while b.length() as uint > n as uint and no_escape(b[n]) {
            n += 1
        }
        if b.length() as uint <= n as uint {
            return (n, io::err_unexpected_eof)
        }
        if b[n] == '"' {
            n += 1
            return (n, nil)
        }
        {
            let (r, rn) = utf8::decode_rune(b[n..])
            when {
                rn > 1 => {
                    n += rn
                }
                r == '\\' => {
                    flags.join(STRING_NON_VERBATIM)
                    resume_offset = n
                    if b.length() as uint < (n + 2) as uint {
                        return (resume_offset, io::err_unexpected_eof)
                    }
                    {
                        let r = b[n + 1]
                        when r is {
                            '/' => {
                                flags.join(STRING_NON_CANONICAL)
                                n += 2
                            }
                            '"' | '\\' | 'b' | 'f' | 'n' | 'r' | 't' => {
                                n += 2
                            }
                            'u' => {
                                if b.length() as uint < (n + 6) as uint {
                                    if has_escaped_utf16_prefix(b[n..], false) {
                                        return (resume_offset, io::err_unexpected_eof)
                                    }
                                    flags.join(STRING_NON_CANONICAL)
                                    return (n, new_invalid_escape_sequence_error(b[n..]))
                                }
                                let (v1, ok) = parse_hex_uint16(b[n + 2..<n + 6])
                                if not ok {
                                    flags.join(STRING_NON_CANONICAL)
                                    return (n, new_invalid_escape_sequence_error(b[n..<n + 6]))
                                }
                                when v1 is {
                                    '\b' | '\f' | '\n' | '\r' | '\t' => {
                                        flags.join(STRING_NON_CANONICAL)
                                    }
                                    _ => {
                                        if v1 >= ' ' {
                                            flags.join(STRING_NON_CANONICAL)
                                        } else {
                                            for c in b[n + 2..<n + 6] {
                                                if 'A' <= c and c <= 'F' {
                                                    flags.join(STRING_NON_CANONICAL)
                                                }
                                            }
                                        }
                                    }
                                }
                                n += 6
                                let mutable r = v1 as character
                                if validate_utf8 and utf16::is_surrogate(r) {
                                    if b.length() as uint < (n + 6) as uint {
                                        if has_escaped_utf16_prefix(b[n..], true) {
                                            return (resume_offset, io::err_unexpected_eof)
                                        }
                                        flags.join(STRING_NON_CANONICAL)
                                        return (n - 6, new_invalid_escape_sequence_error(b[n - 6..]))
                                    } else {
                                        {
                                            let (v2, ok) = parse_hex_uint16(b[n + 2..<n + 6])
                                            if b[n] != '\\' or b[n + 1] != 'u' or not ok {
                                                flags.join(STRING_NON_CANONICAL)
                                                return (n - 6, new_invalid_escape_sequence_error(b[n - 6..<n + 6]))
                                            } else {
                                                {
                                                    r = utf16::decode_rune(v1 as character, v2 as character)
                                                    if r == utf8::RUNE_ERROR {
                                                        flags.join(STRING_NON_CANONICAL)
                                                        return (n - 6, new_invalid_escape_sequence_error(b[n - 6..<n + 6]))
                                                    } else {
                                                        n += 6
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            _ => {
                                flags.join(STRING_NON_CANONICAL)
                                return (n, new_invalid_escape_sequence_error(b[n..<n + 2]))
                            }
                        }
                    }
                }
                r == utf8::RUNE_ERROR => {
                    if not utf8::full_rune(b[n..]) {
                        return (n, io::err_unexpected_eof)
                    }
                    flags.join(STRING_NON_VERBATIM | STRING_NON_CANONICAL)
                    if validate_utf8 {
                        return (n, err_invalid_utf8)
                    }
                    n += 1
                }
                r < ' ' => {
                    flags.join(STRING_NON_VERBATIM | STRING_NON_CANONICAL)
                    return (n, new_invalid_character_error(b[n..], "in string (expecting non-control character)"))
                }
                _ => {
                    panic("BUG: unhandled character " + quote_rune(b[n..]))
                }
            }
        }
    }
    return (n, io::err_unexpected_eof)
}

// append_unquote appends the unescaped form of a JSON string in src to dst.
// Any invalid UTF-8 within the string will be replaced with utf8.RuneError,
// but the error will be specified as having encountered such an error.
// The input must be an entire JSON string with no surrounding whitespace.
export function append_unquote(mutable dst: [byte], src: [byte]) -> ([byte], Error) {
    let mutable err: Error = nil
    dst = slices::grow(dst, src.length())
    let mutable i: integer = 0
    let mutable n: integer = 0
    when {
        (src.length() as uint) == 0 => {
            return (dst, io::err_unexpected_eof)
        }
        src[0] == '"' => {
            (i, n) = (1, 1)
        }
        _ => {
            return (dst, new_invalid_character_error(src, "at start of string (expecting '\"')"))
        }
    }
    while src.length() as uint > n as uint {
        let no_escape = function(c: byte) -> boolean {
            return c < utf8::RUNE_SELF and ' ' <= c and c != '\\' and c != '"'
        }
        while src.length() as uint > n as uint and no_escape(src[n]) {
            n += 1
        }
        if src.length() as uint <= n as uint {
            dst = dst.extend(src[i..<n])
            return (dst, io::err_unexpected_eof)
        }
        if src[n] == '"' {
            dst = dst.extend(src[i..<n])
            n += 1
            if n < src.length() {
                err = new_invalid_character_error(src[n..], "after string value")
            }
            return (dst, err)
        }
        {
            let (r, rn) = utf8::decode_rune(src[n..])
            when {
                rn > 1 => {
                    n += rn
                }
                r == '\\' => {
                    dst = dst.extend(src[i..<n])
                    if src.length() as uint < (n + 2) as uint {
                        return (dst, io::err_unexpected_eof)
                    }
                    {
                        let r = src[n + 1]
                        when r is {
                            '"' | '\\' | '/' => {
                                dst = dst.appending(r)
                                n += 2
                            }
                            'b' => {
                                dst = dst.appending('\b')
                                n += 2
                            }
                            'f' => {
                                dst = dst.appending('\f')
                                n += 2
                            }
                            'n' => {
                                dst = dst.appending('\n')
                                n += 2
                            }
                            'r' => {
                                dst = dst.appending('\r')
                                n += 2
                            }
                            't' => {
                                dst = dst.appending('\t')
                                n += 2
                            }
                            'u' => {
                                if src.length() as uint < (n + 6) as uint {
                                    if has_escaped_utf16_prefix(src[n..], false) {
                                        return (dst, io::err_unexpected_eof)
                                    }
                                    return (dst, new_invalid_escape_sequence_error(src[n..]))
                                }
                                let (v1, ok) = parse_hex_uint16(src[n + 2..<n + 6])
                                if not ok {
                                    return (dst, new_invalid_escape_sequence_error(src[n..<n + 6]))
                                }
                                n += 6
                                let mutable r = v1 as character
                                if utf16::is_surrogate(r) {
                                    r = utf8::RUNE_ERROR
                                    if src.length() as uint < (n + 6) as uint {
                                        if has_escaped_utf16_prefix(src[n..], true) {
                                            return (utf8::append_rune(dst, r), io::err_unexpected_eof)
                                        }
                                        err = new_invalid_escape_sequence_error(src[n - 6..])
                                    } else {
                                        {
                                            let (v2, ok) = parse_hex_uint16(src[n + 2..<n + 6])
                                            if src[n] != '\\' or src[n + 1] != 'u' or not ok {
                                                err = new_invalid_escape_sequence_error(src[n - 6..<n + 6])
                                            } else {
                                                {
                                                    r = utf16::decode_rune(v1 as character, v2 as character)
                                                    if r == utf8::RUNE_ERROR {
                                                        err = new_invalid_escape_sequence_error(src[n - 6..<n + 6])
                                                    } else {
                                                        n += 6
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                dst = utf8::append_rune(dst, r)
                            }
                            _ => {
                                return (dst, new_invalid_escape_sequence_error(src[n..<n + 2]))
                            }
                        }
                    }
                    i = n
                }
                r == utf8::RUNE_ERROR => {
                    dst = dst.extend(src[i..<n])
                    if not utf8::full_rune(src[n..]) {
                        return (dst, io::err_unexpected_eof)
                    }
                    dst = dst.extend("\uFFFD")
                    n += rn
                    i = n
                    err = err_invalid_utf8
                }
                r < ' ' => {
                    dst = dst.extend(src[i..<n])
                    return (dst, new_invalid_character_error(src[n..], "in string (expecting non-control character)"))
                }
                _ => {
                    panic("BUG: unhandled character " + quote_rune(src[n..]))
                }
            }
        }
    }
    dst = dst.extend(src[i..<n])
    return (dst, io::err_unexpected_eof)
}

// has_escaped_utf16_prefix reports whether b is possibly
// the truncated prefix of a \uFFFF escape sequence.
function has_escaped_utf16_prefix(b: [byte], lower_surrogate_half: boolean) -> boolean {
    for i in 0..<b.length() {
        {
            let c = b[i]
            when {
                i == 0 and c != '\\' => {
                    return false
                }
                i == 1 and c != 'u' => {
                    return false
                }
                i == 2 and lower_surrogate_half and c != 'd' and c != 'D' => {
                    return false
                }
                i == 3 and lower_surrogate_half and not ('c' <= c and c <= 'f') and not ('C' <= c and c <= 'F') => {
                    return false
                }
                i >= 2 and i < 6 and not ('0' <= c and c <= '9') and not ('a' <= c and c <= 'f') and not ('A' <= c and c <= 'F') => {
                    return false
                }
            }
        }
    }
    return true
}

// unquote_may_copy returns the unescaped form of b.
// If there are no escaped characters, the output is simply a subslice of
// the input with the surrounding quotes removed.
// Otherwise, a new buffer is allocated for the output.
// It assumes the input is valid.
export function unquote_may_copy(mutable b: [byte], is_verbatim: boolean) -> [byte] {
    if is_verbatim {
        return b["\"".length()..<b.length() - "\"".length()]
    }
    (b, _) = append_unquote(nil, b)
    return b
}

// consume_simple_number consumes the next JSON number per RFC 7159, section 6
// but is limited to the grammar for a non-negative integer.
// It returns 0 if it is invalid or more complicated than a simple integer,
// in which case ConsumeNumber should be called.
export function consume_simple_number(b: [byte]) -> integer {
    let mutable n: integer = 0
    if b.length() > 0 {
        if b[0] == '0' {
            n += 1
        } else if '1' <= b[0] and b[0] <= '9' {
            n += 1
            while b.length() > n and ('0' <= b[n] and b[n] <= '9') {
                n += 1
            }
        } else {
            return 0
        }
        if b.length() as uint <= n as uint or (b[n] != '.' and b[n] != 'e' and b[n] != 'E') {
            return n
        }
    }
    return 0
}

export type ConsumeNumberState = uint

const CONSUME_NUMBER_INIT: ConsumeNumberState = 0

const BEFORE_INTEGER_DIGITS: ConsumeNumberState = 1

const WITHIN_INTEGER_DIGITS: ConsumeNumberState = 2

const BEFORE_FRACTIONAL_DIGITS: ConsumeNumberState = 3

const WITHIN_FRACTIONAL_DIGITS: ConsumeNumberState = 4

const BEFORE_EXPONENT_DIGITS: ConsumeNumberState = 5

const WITHIN_EXPONENT_DIGITS: ConsumeNumberState = 6

// consume_number consumes the next JSON number per RFC 7159, section 6.
// It reports the number of bytes consumed and whether an error was encountered.
// If the input appears truncated, it returns io.ErrUnexpectedEOF.
// Note that JSON numbers are not self-terminating.
// If the entire input is consumed, then the caller needs to consider whether
// there may be subsequent unread data that may still be part of this number.
export function consume_number(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, _, err) = consume_number_resumable(b, 0, CONSUME_NUMBER_INIT)
    return (n, err)
}

// consume_number_resumable is identical to ConsumeNumber but supports resuming
// from a previous call that returned io.ErrUnexpectedEOF.
export function consume_number_resumable(b: [byte], mutable resume_offset: integer, mutable state: ConsumeNumberState) -> (integer, ConsumeNumberState, Error) {
    let mutable n: integer = 0
    n = resume_offset
    if state > CONSUME_NUMBER_INIT {
        when state is {
            WITHIN_INTEGER_DIGITS | WITHIN_FRACTIONAL_DIGITS | WITHIN_EXPONENT_DIGITS => {
                while b.length() as uint > n as uint and ('0' <= b[n] and b[n] <= '9') {
                    n += 1
                }
                if b.length() as uint <= n as uint {
                    return (n, state, nil)
                }
                state += 1
            }
        }
        when state is {
            BEFORE_INTEGER_DIGITS => {
                jump 'before_integer
            }
            BEFORE_FRACTIONAL_DIGITS => {
                jump 'before_fractional
            }
            BEFORE_EXPONENT_DIGITS => {
                jump 'before_exponent
            }
            _ => {
                return (n, state, nil)
            }
        }
    }
    label 'before_integer:
    resume_offset = n
    if b.length() as uint > 0 and b[0] == '-' {
        n += 1
    }
    when {
        (b.length() as uint) <= (n as uint) => {
            return (resume_offset, BEFORE_INTEGER_DIGITS, io::err_unexpected_eof)
        }
        b[n] == '0' => {
            n += 1
            state = BEFORE_FRACTIONAL_DIGITS
        }
        '1' <= b[n] and b[n] <= '9' => {
            n += 1
            while b.length() as uint > n as uint and ('0' <= b[n] and b[n] <= '9') {
                n += 1
            }
            state = WITHIN_INTEGER_DIGITS
        }
        _ => {
            return (n, state, new_invalid_character_error(b[n..], "in number (expecting digit)"))
        }
    }
    label 'before_fractional:
    if b.length() as uint > n as uint and b[n] == '.' {
        resume_offset = n
        n += 1
        when {
            (b.length() as uint) <= (n as uint) => {
                return (resume_offset, BEFORE_FRACTIONAL_DIGITS, io::err_unexpected_eof)
            }
            '0' <= b[n] and b[n] <= '9' => {
                n += 1
            }
            _ => {
                return (n, state, new_invalid_character_error(b[n..], "in number (expecting digit)"))
            }
        }
        while b.length() as uint > n as uint and ('0' <= b[n] and b[n] <= '9') {
            n += 1
        }
        state = WITHIN_FRACTIONAL_DIGITS
    }
    label 'before_exponent:
    if b.length() as uint > n as uint and (b[n] == 'e' or b[n] == 'E') {
        resume_offset = n
        n += 1
        if b.length() as uint > n as uint and (b[n] == '-' or b[n] == '+') {
            n += 1
        }
        when {
            (b.length() as uint) <= (n as uint) => {
                return (resume_offset, BEFORE_EXPONENT_DIGITS, io::err_unexpected_eof)
            }
            '0' <= b[n] and b[n] <= '9' => {
                n += 1
            }
            _ => {
                return (n, state, new_invalid_character_error(b[n..], "in number (expecting digit)"))
            }
        }
        while b.length() as uint > n as uint and ('0' <= b[n] and b[n] <= '9') {
            n += 1
        }
        state = WITHIN_EXPONENT_DIGITS
    }
    return (n, state, nil)
}

// parse_hex_uint16 is similar to strconv.ParseUint,
// but operates directly on [byte] and is optimized for base-16.
// See https://go.dev/issue/42429.
function parse_hex_uint16(b: [byte]) -> (uint16, boolean) {
    let mutable v: uint16 = 0
    if b.length() != 4 {
        return (0, false)
    }
    for i in 0..<4 {
        let mutable c = b[i]
        when {
            '0' <= c and c <= '9' => {
                c = c - '0'
            }
            'a' <= c and c <= 'f' => {
                c = 10 + c - 'a'
            }
            'A' <= c and c <= 'F' => {
                c = 10 + c - 'A'
            }
            _ => {
                return (0, false)
            }
        }
        v = v * 16 + (c as uint16)
    }
    return (v, true)
}

// parse_uint parses b as a decimal unsigned integer according to
// a strict subset of the JSON number grammar, returning the value if valid.
// It returns (0, false) if there is a syntax error and
// returns (math.MaxUint64, false) if there is an overflow.
export function parse_uint(b: [byte]) -> (uint64, boolean) {
    let mutable v: uint64 = 0
    const UNSAFE_WIDTH = 20
    let mutable n: integer = 0
    while b.length() > n and ('0' <= b[n] and b[n] <= '9') {
        v = 10 * v + ((b[n] - '0') as uint64)
        n += 1
    }
    when {
        n == 0 or b.length() != n or (b[0] == '0' and (b as string) != "0") => {
            return (0, false)
        }
        n >= UNSAFE_WIDTH and (b[0] != '1' or v < 1e19 or n > UNSAFE_WIDTH) => {
            return (math::MAX_UINT64, false)
        }
    }
    return (v, true)
}

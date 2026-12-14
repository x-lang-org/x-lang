// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/internal/jsonwire/encode.go
module jsonwire

import math
import slices
import strconv
import unicode.utf16
import unicode.utf8
import encoding.json.internal.jsonflags

// escape_ascii reports whether the ASCII character needs to be escaped.
// It conservatively assumes EscapeForHTML.
let escape_ascii: [byte; 128] = [
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0
]

// need_escape reports whether src needs escaping of any characters.
// It conservatively assumes EscapeForHTML and EscapeForJS.
// It reports true for inputs with invalid UTF-8.
export function need_escape(src: [byte]) -> boolean {
    let mutable i: integer = 0
    while src.length() as uint > i as uint {
        {
            let c = src[i]
            if c < utf8::RUNE_SELF {
                if escape_ascii[c] > 0 {
                    return true
                }
                i += 1
            } else {
                let (r, rn) = utf8::decode_rune(src[i..])
                if r == utf8::RUNE_ERROR or r == '\u2028' or r == '\u2029' {
                    return true
                }
                i += rn
            }
        }
    }
    return false
}

// append_quote appends src to dst as a JSON string per RFC 7159, section 7.
// It takes in flags and respects the following:
// - EscapeForHTML escapes '<', '>', and '&'.
// - EscapeForJS escapes '\u2028' and '\u2029'.
// - AllowInvalidUTF8 avoids reporting an error for invalid UTF-8.
// Regardless of whether AllowInvalidUTF8 is specified,
// invalid bytes are replaced with the Unicode replacement character ('\ufffd').
// If no escape flags are set, then the shortest representable form is used,
// which is also the canonical form for strings (RFC 8785, section 3.2.2.2).
export function append_quote(mutable dst: [byte], src: [byte], flags: &jsonflags::Flags) -> ([byte], Error) {
    let mutable i: integer = 0
    let mutable n: integer = 0
    let mutable has_invalid_utf8: boolean = false
    dst = slices::grow(dst, "\"".length() + src.length() + "\"".length())
    dst = dst.appending('"')
    while src.length() as uint > n as uint {
        {
            let c = src[n]
            if c < utf8::RUNE_SELF {
                n += 1
                if escape_ascii[c] == 0 {
                    continue
                }
                if not (c == '<' or c == '>' or c == '&') or flags.get(jsonflags::ESCAPE_FOR_HTML) {
                    dst = dst.extend(src[i..<n - 1])
                    dst = append_escaped_ascii(dst, c)
                    i = n
                }
            } else {
                let (r, rn) = utf8::decode_rune(src[n..])
                n += rn
                if r != utf8::RUNE_ERROR and r != '\u2028' and r != '\u2029' {
                    continue
                }
                when {
                    is_invalid_utf8(r, rn) => {
                        has_invalid_utf8 = true
                        dst = dst.extend(src[i..<n - rn])
                        dst = dst.extend("\ufffd")
                        i = n
                    }
                    (r == '\u2028' or r == '\u2029') and flags.get(jsonflags::ESCAPE_FOR_JS) => {
                        dst = dst.extend(src[i..<n - rn])
                        dst = append_escaped_unicode(dst, r)
                        i = n
                    }
                }
            }
        }
    }
    dst = dst.extend(src[i..<n])
    dst = dst.appending('"')
    if has_invalid_utf8 and not flags.get(jsonflags::ALLOW_INVALID_UTF8) {
        return (dst, err_invalid_utf8)
    }
    return (dst, nil)
}

function append_escaped_ascii(mutable dst: [byte], c: byte) -> [byte] {
    when c is {
        '"' | '\\' => {
            dst = dst.appending_all(['\\', c])
        }
        '\b' => {
            dst = dst.extend("\\b")
        }
        '\f' => {
            dst = dst.extend("\\f")
        }
        '\n' => {
            dst = dst.extend("\\n")
        }
        '\r' => {
            dst = dst.extend("\\r")
        }
        '\t' => {
            dst = dst.extend("\\t")
        }
        _ => {
            dst = append_escaped_utf16(dst, c as uint16)
        }
    }
    return dst
}

function append_escaped_unicode(mutable dst: [byte], r: character) -> [byte] {
    {
        let (r1, r2) = utf16::encode_rune(r)
        if r1 != '\ufffd' and r2 != '\ufffd' {
            dst = append_escaped_utf16(dst, r1 as uint16)
            dst = append_escaped_utf16(dst, r2 as uint16)
        } else {
            dst = append_escaped_utf16(dst, r as uint16)
        }
    }
    return dst
}

function append_escaped_utf16(dst: [byte], x: uint16) -> [byte] {
    const HEX = "0123456789abcdef"
    return dst.appending_all(['\\', 'u', HEX[(x >> 12) & 0xf], HEX[(x >> 8) & 0xf], HEX[(x >> 4) & 0xf], HEX[(x >> 0) & 0xf]])
}

// reformat_string consumes a JSON string from src and appends it to dst,
// reformatting it if necessary according to the specified flags.
// It returns the appended output and the number of consumed input bytes.
export function reformat_string(mutable dst: [byte], src: [byte], flags: &jsonflags::Flags) -> ([byte], integer, Error) {
    let mutable val_flags: ValueFlags = 0
    let (n, err) = consume_string(&val_flags, src, not flags.get(jsonflags::ALLOW_INVALID_UTF8))
    if err != nil {
        return (dst, n, err)
    }
    if not flags.get(jsonflags::ANY_ESCAPE) and (val_flags.is_canonical() or flags.get(jsonflags::PRESERVE_RAW_STRINGS)) {
        dst = dst.extend(src[..<n])
        return (dst, n, nil)
    }
    if flags.get(jsonflags::PRESERVE_RAW_STRINGS) {
        let mutable i: integer = 0
        let mutable last_append_index: integer = 0
        while i < n {
            {
                let c = src[i]
                if c < utf8::RUNE_SELF {
                    if (c == '<' or c == '>' or c == '&') and flags.get(jsonflags::ESCAPE_FOR_HTML) {
                        dst = dst.extend(src[last_append_index..<i])
                        dst = append_escaped_ascii(dst, c)
                        last_append_index = i + 1
                    }
                    i += 1
                } else {
                    let (r, rn) = utf8::decode_rune(src[i..])
                    if (r == '\u2028' or r == '\u2029') and flags.get(jsonflags::ESCAPE_FOR_JS) {
                        dst = dst.extend(src[last_append_index..<i])
                        dst = append_escaped_unicode(dst, r)
                        last_append_index = i + rn
                    }
                    i += rn
                }
            }
        }
        return (dst.extend(src[last_append_index..<n]), n, nil)
    }
    let (b, _) = append_unquote(nil, src[..<n])
    (dst, _) = append_quote(dst, b, flags)
    return (dst, n, nil)
}

// append_float appends src to dst as a JSON number per RFC 7159, section 6.
// It formats numbers similar to the ES6 number-to-string conversion.
// See https://go.dev/issue/14135.
// The output is identical to ECMA-262, 6th edition, section 7.1.12.1 and with
// RFC 8785, section 3.2.2.3 for 64-bit floating-point numbers except for -0,
// which is formatted as -0 instead of just 0.
// For 32-bit floating-point numbers,
// the output is a 32-bit equivalent of the algorithm.
// Note that ECMA-262 specifies no algorithm for 32-bit numbers.
export function append_float(mutable dst: [byte], mutable src: float, bits: integer) -> [byte] {
    if bits == 32 {
        src = src as float32 as float
    }
    let abs = math::abs(src)
    let mutable fmt = 'f' as byte
    if abs != 0 {
        if (bits == 64 and (abs as float < 1e-6 or abs as float >= 1e21)) or (bits == 32 and (abs as float32 < 1e-6 or abs as float32 >= 1e21)) {
            fmt = 'e'
        }
    }
    dst = strconv::append_float(dst, src, fmt, -1, bits)
    if fmt == 'e' {
        let n = dst.length()
        if n >= 4 and dst[n - 4] == 'e' and dst[n - 3] == '-' and dst[n - 2] == '0' {
            dst[n - 2] = dst[n - 1]
            dst = dst[..<n - 1]
        }
    }
    return dst
}

// reformat_number consumes a JSON number from src and appends it to dst,
// canonicalizing it if specified.
// It returns the appended output and the number of consumed input bytes.
export function reformat_number(mutable dst: [byte], src: [byte], flags: &jsonflags::Flags) -> ([byte], integer, Error) {
    let (n, err) = consume_number(src)
    if err != nil {
        return (dst, n, err)
    }
    if not flags.get(jsonflags::CANONICALIZE_NUMBERS) {
        dst = dst.extend(src[..<n])
        return (dst, n, nil)
    }
    let mutable is_float: boolean = false
    for c in src[..<n] {
        if c == '.' or c == 'e' or c == 'E' {
            is_float = true
            break
        }
    }
    when {
        src[..<n] as string == "-0" => {
            break
        }
        is_float => {
            if not flags.get(jsonflags::CANONICALIZE_RAW_FLOATS) {
                dst = dst.extend(src[..<n])
                return (dst, n, nil)
            }
        }
        _ => {
            // As an optimization, we can copy integer numbers below 2⁵³ verbatim
            // since the canonical form is always identical.
            const MAX_EXACT_INTEGER_DIGITS = 16
            if not flags.get(jsonflags::CANONICALIZE_RAW_INTS) or n < MAX_EXACT_INTEGER_DIGITS {
                dst = dst.extend(src[..<n])
                return (dst, n, nil)
            }
        }
    }
    let (mutable fv, _) = strconv::parse_float(src[..<n] as string, 64)
    when {
        fv == 0 => {
            fv = 0
        }
        math::is_inf(fv, +1) => {
            fv = +math::MAX_FLOAT64
        }
        math::is_inf(fv, -1) => {
            fv = -math::MAX_FLOAT64
        }
    }
    return (append_float(dst, fv, 64), n, nil)
}

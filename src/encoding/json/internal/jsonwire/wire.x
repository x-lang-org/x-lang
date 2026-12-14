// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2
// Package jsonwire implements stateless functionality for handling JSON text.

// Translated from go1.27.5 src/encoding/json/internal/jsonwire/wire.go
module jsonwire

import cmp
import errors
import strconv
import strings
import unicode
import unicode.utf16
import unicode.utf8

// trim_suffix_whitespace trims JSON whitespace from the end of b.
export function trim_suffix_whitespace(b: [byte]) -> [byte] {
    let mutable n = b.length() - 1
    while n >= 0 and (b[n] == ' ' or b[n] == '\t' or b[n] == '\r' or b[n] == '\n') {
        n -= 1
    }
    return b[..<n + 1]
}

// trim_suffix_string trims a valid JSON string at the end of b.
// The behavior is undefined if there is not a valid JSON string present.
export function trim_suffix_string(mutable b: [byte]) -> [byte] {
    if b.length() > 0 and b[b.length() - 1] == '"' {
        b = b[..<b.length() - 1]
    }
    while b.length() >= 2 and not (b[b.length() - 1] == '"' and b[b.length() - 2] != '\\') {
        b = b[..<b.length() - 1]
    }
    if b.length() > 0 and b[b.length() - 1] == '"' {
        b = b[..<b.length() - 1]
    }
    return b
}

// has_suffix_byte reports whether b ends with c.
export function has_suffix_byte(b: [byte], c: byte) -> boolean {
    return b.length() > 0 and b[b.length() - 1] == c
}

// trim_suffix_byte removes c from the end of b if it is present.
export function trim_suffix_byte(b: [byte], c: byte) -> [byte] {
    if b.length() > 0 and b[b.length() - 1] == c {
        return b[..<b.length() - 1]
    }
    return b
}

// quote_rune quotes the first character in the input.
export function quote_rune(b: [byte]) -> string {
    let (r, n) = utf8::decode_rune(b)
    if r == utf8::RUNE_ERROR and n == 1 {
        return "'\\x" + strconv::format_uint(b[0] as uint64, 16) + "'"
    }
    return strconv::quote_rune(r)
}

// compare_utf16 lexicographically compares x to y according
// to the UTF-16 codepoints of the UTF-8 encoded input strings.
// This implements the ordering specified in RFC 8785, section 3.2.3.
export function compare_utf16(mutable x: [byte], mutable y: [byte]) -> integer {
    let is_utf16_self = function(r: character) -> boolean {
        return ('\u0000' <= r and r <= '\uD7FF') or ('\uE000' <= r and r <= '\uFFFF')
    }
    loop {
        if x.length() == 0 or y.length() == 0 {
            return cmp::compare(x.length(), y.length())
        }
        if x[0] < utf8::RUNE_SELF or y[0] < utf8::RUNE_SELF {
            if x[0] != y[0] {
                return cmp::compare(x[0], y[0])
            }
            (x, y) = (x[1..], y[1..])
            continue
        }
        let (mutable rx, nx) = utf8::decode_rune(x)
        let (mutable ry, ny) = utf8::decode_rune(y)
        let selfx = is_utf16_self(rx)
        let selfy = is_utf16_self(ry)
        when {
            selfx and not selfy => {
                (ry, _) = utf16::encode_rune(ry)
            }
            selfy and not selfx => {
                (rx, _) = utf16::encode_rune(rx)
            }
        }
        if rx != ry {
            return cmp::compare(rx, ry)
        }
        if is_invalid_utf8(rx, nx) or is_invalid_utf8(ry, ny) {
            if x[0] != y[0] {
                return cmp::compare(x[0], y[0])
            }
        }
        (x, y) = (x[nx..], y[ny..])
    }
}

// TODO(https://go.dev/issue/70547): Use utf8.ErrInvalid instead.
export let err_invalid_utf8 = errors::new("invalid UTF-8")

export function new_invalid_character_error<Bytes: [byte] | string>(prefix: Bytes, where: string) -> Error {
    let (_, n) = utf8::decode_rune(prefix as [byte])
    return &InvalidTextError { label: "character", what: prefix[..<n] as string, where: where }
}

export function new_invalid_escape_sequence_error<Bytes: [byte] | string>(what: Bytes) -> Error {
    if what.length() > 6 {
        return &InvalidTextError { label: "surrogate pair", what: what as string, where: "in string" }
    }
    return &InvalidTextError { label: "escape sequence", what: what as string, where: "in string" }
}

export struct InvalidTextError {
    export label: string,
    export what: string,
    export where: string,
}

export function (e: &InvalidTextError).error() -> string {
    let mutable what: string = ""
    let need_escape = strings::contains_func(e.what, function(r: character) -> boolean {
        return r == '`' or r == utf8::RUNE_ERROR or unicode::is_space(r) or not unicode::is_print(r)
    })
    when {
        utf8::rune_count(e.what as [byte]) == 1 => {
            what = quote_rune(e.what as [byte])
        }
        need_escape => {
            what = strconv::quote(e.what)
        }
        _ => {
            what = "`" + e.what + "`"
        }
    }
    return strings::trim_suffix("invalid " + e.label + " " + what + " " + e.where, " ")
}

// truncate_pointer optionally truncates the JSON pointer,
// enforcing that the length roughly does not exceed n.
export function truncate_pointer(s: string, n: integer) -> string {
    if s.length() <= n {
        return s
    }
    let mutable i = n / 2
    let mutable j = s.length() - n / 2
    {
        let k = strings::last_index_byte(s[..<i], '/')
        if k > 0 {
            i = k
        }
    }
    {
        let k = strings::index_byte(s[j..], '/')
        if k >= 0 {
            j += k + "/".length()
        }
    }
    while i > 0 and is_invalid_utf8(utf8::decode_last_rune_in_string(s[..<i])) {
        i -= 1
    }
    while j < s.length() and is_invalid_utf8(utf8::decode_rune_in_string(s[j..])) {
        j += 1
    }
    let mutable middle: string = ""
    when strings::count(s[i..<j], "/") is {
        0 => {
            middle = "…"
        }
        1 => {
            middle = "…/…"
        }
        _ => {
            middle = "…/…/…"
        }
    }
    if strings::has_prefix(s[i..<j], "/") and middle != "…" {
        middle = strings::trim_prefix(middle, "…")
    }
    if strings::has_suffix(s[i..<j], "/") and middle != "…" {
        middle = strings::trim_suffix(middle, "…")
    }
    return s[..<i] + middle + s[j..]
}

function is_invalid_utf8(r: character, rn: integer) -> boolean {
    return r == utf8::RUNE_ERROR and rn == 1
}

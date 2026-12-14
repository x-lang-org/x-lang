// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package mediatype parses MIME media types.

// Translated from go1.27.5 src/internal/mediatype/mediatype.go
module mediatype

import errors
import strings
import unicode

export let err_invalid_media_parameter = errors::new("mime: invalid media parameter")

export let err_no_media_type = errors::new("mime: no media type")

export let err_no_slash_after_first_token = errors::new("mime: expected slash after first token")

export let err_no_token_after_slash = errors::new("mime: expected token after slash")

export let err_unexpected_content_after_media_subtype = errors::new("mime: unexpected content after media subtype")

// parse parses the media type (or disposition) prefix of v,
// returning the lowercased, trimmed type and the unparsed parameter remainder.
export function parse(v: string) -> (string, string, Error) {
    let mutable mediatype: string = ""
    let mutable params: string = ""
    let (base, _, ok) = strings::cut(v, ";")
    mediatype = strings::trim_space(strings::to_lower(base))
    {
        let err = check_media_type_disposition(mediatype)
        if err != nil {
            return ("", "", err)
        }
    }
    if ok {
        params = v[base.length()..]
    }
    return (mediatype, params, nil)
}

// A Param specifies a media type parameter to extract with `parse_params`.
export struct Param {
    export name: string,
    export allow_ext: boolean,
    export is_set: boolean,
    export value: string,
    ext_value: string,
    ext_is_set: boolean,
}

// parse_params parses parameters from v (the params remainder returned by `parse`)
// and populates matching entries in params. Unknown parameters are validated
// syntactically and ignored.
export function parse_params(mutable v: string, mutable params: [Param]) -> Error {
    while v != "" {
        let (mutable name, val, rest, err) = next_param(v)
        if err != nil {
            return err
        }
        if name == "" {
            break
        }
        v = rest
        let mutable is_ext: boolean = false
        (name, is_ext) = strings::cut_suffix(name, "*")
        for i in 0..<params.length() {
            let mutable p = &params[i]
            if p.name != name {
                continue
            }
            if is_ext {
                if not p.allow_ext {
                    break
                }
                if p.ext_is_set and p.ext_value != val {
                    return err_invalid_media_parameter
                }
                p.ext_value = val
                p.ext_is_set = true
                break
            }
            if p.is_set and p.value != val {
                return err_invalid_media_parameter
            }
            p.value = val
            p.is_set = true
            break
        }
    }
    for i in 0..<params.length() {
        let mutable p = &params[i]
        if p.ext_is_set {
            {
                let (dec, ok) = decode_ext_value(p.ext_value)
                if ok {
                    p.value = dec
                    p.is_set = true
                }
            }
        }
    }
    return nil
}

// next_param parses the next parameter from params, returning the lowercased
// parameter name, its unquoted value, and the remaining unparsed string.
// When no parameters remain (including after a trailing semicolon),
// NextParam returns "", "", "", nil.
// It does not interpret RFC 2231 continuations or *-encoded parameters.
export function next_param(params: string) -> (string, string, string, Error) {
    let mutable key: string = ""
    let mutable value: string = ""
    let mutable rest: string = ""
    let v = strings::trim_left_func(params, unicode::is_space)
    if v.length() == 0 {
        return ("", "", "", nil)
    }
    (key, value, rest) = consume_media_param(v)
    if key == "" {
        if strings::trim_space(rest) == ";" {
            return ("", "", "", nil)
        }
        return ("", "", "", err_invalid_media_parameter)
    }
    return (key, value, rest, nil)
}

// decode_ext_value decodes an RFC 2231 / RFC 5987 extended parameter value
// of the form charset'language'value. Only US-ASCII and UTF-8 charsets
// are supported.
export function decode_ext_value(mutable v: string) -> (string, boolean) {
    let mutable charset: string = ""
    let mutable ok: boolean = false
    (charset, v, ok) = strings::cut(v, "'")
    if not ok {
        return ("", false)
    }
    let mutable ext_other_vals: string = ""
    (_, ext_other_vals, ok) = strings::cut(v, "'")
    if not ok {
        return ("", false)
    }
    charset = strings::to_lower(charset)
    when charset is {
        "us-ascii" | "utf-8" => {
        }
        _ => {
            return ("", false)
        }
    }
    return percent_hex_unescape(ext_other_vals)
}

// percent_hex_unescape unescapes %XX hex sequences in s.
export function percent_hex_unescape(s: string) -> (string, boolean) {
    let mutable percents = 0
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] != '%' {
                i += 1
                continue
            }
            percents += 1
            if i + 2 >= s.length() or not ishex(s[i + 1]) or not ishex(s[i + 2]) {
                return ("", false)
            }
            i += 3
        }
    }
    if percents == 0 {
        return (s, true)
    }
    let mutable t = ([byte])::with_length(s.length() - 2 * percents)
    let mutable j = 0
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '%' => {
                    t[j] = (unhex(s[i + 1]) << 4) | unhex(s[i + 2])
                    j += 1
                    i += 3
                }
                _ => {
                    t[j] = s[i]
                    j += 1
                    i += 1
                }
            }
        }
    }
    return (t as string, true)
}

function ishex(c: byte) -> boolean {
    when {
        '0' <= c and c <= '9' => {
            return true
        }
        'a' <= c and c <= 'f' => {
            return true
        }
        'A' <= c and c <= 'F' => {
            return true
        }
    }
    return false
}

function unhex(c: byte) -> byte {
    when {
        '0' <= c and c <= '9' => {
            return c - '0'
        }
        'a' <= c and c <= 'f' => {
            return c - 'a' + 10
        }
        'A' <= c and c <= 'F' => {
            return c - 'A' + 10
        }
    }
    return 0
}

function check_media_type_disposition(s: string) -> Error {
    let (typ, mutable rest) = consume_token(s)
    if typ == "" {
        return err_no_media_type
    }
    if rest == "" {
        return nil
    }
    let mutable ok: boolean = false
    {
        (rest, ok) = strings::cut_prefix(rest, "/")
        if not ok {
            return err_no_slash_after_first_token
        }
    }
    let mutable subtype: string = ""
    (subtype, rest) = consume_token(rest)
    if subtype == "" {
        return err_no_token_after_slash
    }
    if rest != "" {
        return err_unexpected_content_after_media_subtype
    }
    return nil
}

// consume_token consumes a token from the beginning of provided
// string, per RFC 2045 section 5.1 (referenced from 2183), and returns
// the token consumed and the rest of the string. Returns ("", v) on
// failure to consume at least one character.
function consume_token(v: string) -> (string, string) {
    for i in 0..<v.length() {
        if not is_token_char(v[i]) {
            return (v[..<i], v[i..])
        }
    }
    return (v, "")
}

// consume_value consumes a "value" per RFC 2045, where a value is
// either a 'token' or a 'quoted-string'. On success, consumeValue
// returns the value consumed (and de-quoted/escaped, if a
// quoted-string) and the rest of the string. On failure, returns
// ("", v).
function consume_value(v: string) -> (string, string) {
    let value: string = ""
    let rest: string = ""
    if v == "" {
        return (value, rest)
    }
    if v[0] != '"' {
        return consume_token(v)
    }
    let mutable buffer = strings::Builder {}
    let mutable has_escape = false
    {
        let mutable i = 1
        while i < v.length() {
            let r = v[i]
            if r == '"' {
                if not has_escape {
                    return (v[1..<i], v[i + 1..])
                }
                return (buffer.string(), v[i + 1..])
            }
            if r == '\\' and i + 1 < v.length() and is_t_special(v[i + 1]) {
                if not has_escape {
                    buffer.write_string(v[1..<i])
                    has_escape = true
                }
                buffer.write_byte(v[i + 1])
                i += 1
                i += 1
                continue
            }
            if r == '\r' or r == '\n' {
                return ("", v)
            }
            if has_escape {
                buffer.write_byte(r)
            }
            i += 1
        }
    }
    return ("", v)
}

function consume_media_param(v: string) -> (string, string, string) {
    let mutable param: string = ""
    let mutable value: string = ""
    let mutable rest: string = ""
    rest = strings::trim_left_func(v, unicode::is_space)
    let mutable ok: boolean = false
    {
        (rest, ok) = strings::cut_prefix(rest, ";")
        if not ok {
            return ("", "", v)
        }
    }
    rest = strings::trim_left_func(rest, unicode::is_space)
    (param, rest) = consume_token(rest)
    param = strings::to_lower(param)
    if param == "" {
        return ("", "", v)
    }
    rest = strings::trim_left_func(rest, unicode::is_space)
    {
        (rest, ok) = strings::cut_prefix(rest, "=")
        if not ok {
            return ("", "", v)
        }
    }
    rest = strings::trim_left_func(rest, unicode::is_space)
    let mutable rest2: string = ""
    (value, rest2) = consume_value(rest)
    if value == "" and rest2 == rest {
        return ("", "", v)
    }
    rest = rest2
    return (param, value, rest)
}

// is_t_special reports whether c is in 'tspecials' as defined by RFC
// 1521 and RFC 2045.
function is_t_special(c: byte) -> boolean {
    // tspecials :=  "(" / ")" / "<" / ">" / "@" /
    // "," / ";" / ":" / "\" / <">
    // "/" / "[" / "]" / "?" / "="
    const MASK = 0 | (1 << '(') | (1 << ')') | (1 << '<') | (1 << '>') | (1 << '@') | (1 << ',') | (1 << ';') | (1 << ':') | (1 << '\\') | (1 << '"') | (1 << '/') | (1 << '[') | (1 << ']') | (1 << '?') | (1 << '=')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
}

// is_token_char reports whether c is in 'token' as defined by RFC
// 1521 and RFC 2045.
function is_token_char(c: byte) -> boolean {
    // token := 1*<any (US-ASCII) CHAR except SPACE, CTLs,
    // or tspecials>
    const MASK = 0 | (((1 << 10) - 1) << '0') | (((1 << 26) - 1) << 'a') | (((1 << 26) - 1) << 'A') | (1 << '!') | (1 << '#') | (1 << '$') | (1 << '%') | (1 << '&') | (1 << '\'') | (1 << '*') | (1 << '+') | (1 << '-') | (1 << '.') | (1 << '^') | (1 << '_') | (1 << '`') | (1 << '{') | (1 << '|') | (1 << '}') | (1 << '~')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
}

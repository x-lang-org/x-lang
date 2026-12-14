// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run makeisprint.go -output isprint.go

// Translated from go1.27.5 src/strconv/quote.go
module strconv

import unicode.utf8

const LOWERHEX = "0123456789abcdef"

const UPPERHEX = "0123456789ABCDEF"

// contains reports whether the string contains the byte c.
function contains(s: string, c: byte) -> boolean {
    return index(s, c) != -1
}

function quote_with(s: string, quote: byte, asci_ionly: boolean, graphic_only: boolean) -> string {
    return append_quoted_with(([byte])::with_capacity(3 * s.length() / 2), s, quote, asci_ionly, graphic_only) as string
}

function quote_rune_with(r: character, quote: byte, asci_ionly: boolean, graphic_only: boolean) -> string {
    return append_quoted_rune_with(nil, r, quote, asci_ionly, graphic_only) as string
}

function append_quoted_with(mutable buf: [byte], mutable s: string, quote: byte, asci_ionly: boolean, graphic_only: boolean) -> [byte] {
    if buf.capacity() - buf.length() < s.length() {
        let n_buf = ([byte])::with_length_and_capacity(buf.length(), buf.length() + 1 + s.length() + 1)
        n_buf.copy_from(buf)
        buf = n_buf
    }
    buf = buf.appending(quote)
    {
        let mutable r = 0 as character
        let mutable width = 0
        while s.length() > 0 {
            (r, width) = utf8::decode_rune_in_string(s)
            if width == 1 and r == utf8::RUNE_ERROR {
                buf = buf.extend("\\x")
                buf = buf.appending(LOWERHEX[s[0] >> 4])
                buf = buf.appending(LOWERHEX[s[0] & 0xF])
                s = s[width..]
                continue
            }
            buf = append_escaped_rune(buf, r, quote, asci_ionly, graphic_only)
            s = s[width..]
        }
    }
    buf = buf.appending(quote)
    return buf
}

function append_quoted_rune_with(mutable buf: [byte], mutable r: character, quote: byte, asci_ionly: boolean, graphic_only: boolean) -> [byte] {
    buf = buf.appending(quote)
    if not utf8::valid_rune(r) {
        r = utf8::RUNE_ERROR
    }
    buf = append_escaped_rune(buf, r, quote, asci_ionly, graphic_only)
    buf = buf.appending(quote)
    return buf
}

function append_escaped_rune(mutable buf: [byte], mutable r: character, quote: byte, asci_ionly: boolean, graphic_only: boolean) -> [byte] {
    if r == quote as character or r == '\\' {
        buf = buf.appending('\\')
        buf = buf.appending(r as byte)
        return buf
    }
    if asci_ionly {
        if r < utf8::RUNE_SELF and is_print(r) {
            buf = buf.appending(r as byte)
            return buf
        }
    } else if is_print(r) or (graphic_only and is_in_graphic_list(r)) {
        return utf8::append_rune(buf, r)
    }
    when r is {
        '\a' => {
            buf = buf.extend("\\a")
        }
        '\b' => {
            buf = buf.extend("\\b")
        }
        '\f' => {
            buf = buf.extend("\\f")
        }
        '\n' => {
            buf = buf.extend("\\n")
        }
        '\r' => {
            buf = buf.extend("\\r")
        }
        '\t' => {
            buf = buf.extend("\\t")
        }
        '\v' => {
            buf = buf.extend("\\v")
        }
        _ => {
            when {
                r < ' ' or r == 0x7f => {
                    buf = buf.extend("\\x")
                    buf = buf.appending(LOWERHEX[(r as byte) >> 4])
                    buf = buf.appending(LOWERHEX[(r as byte) & 0xF])
                }
                not utf8::valid_rune(r) => {
                    r = 0xFFFD
                    {
                        buf = buf.extend("\\u")
                        {
                            let mutable s = 12
                            while s >= 0 {
                                buf = buf.appending(LOWERHEX[(r >> (s as uint)) & 0xF])
                                s -= 4
                            }
                        }
                    }
                }
                r < 0x10000 => {
                    buf = buf.extend("\\u")
                    {
                        let mutable s = 12
                        while s >= 0 {
                            buf = buf.appending(LOWERHEX[(r >> (s as uint)) & 0xF])
                            s -= 4
                        }
                    }
                }
                _ => {
                    buf = buf.extend("\\U")
                    {
                        let mutable s = 28
                        while s >= 0 {
                            buf = buf.appending(LOWERHEX[(r >> (s as uint)) & 0xF])
                            s -= 4
                        }
                    }
                }
            }
        }
    }
    return buf
}

// quote returns a double-quoted Go string literal representing s. The
// returned string uses Go escape sequences (\t, \n, \xFF, \u0100) for
// control characters and non-printable characters as defined by
// `is_print`.
export function quote(s: string) -> string {
    return quote_with(s, '"', false, false)
}

// append_quote appends a double-quoted Go string literal representing s,
// as generated by `quote`, to dst and returns the extended buffer.
export function append_quote(dst: [byte], s: string) -> [byte] {
    return append_quoted_with(dst, s, '"', false, false)
}

// quote_to_ascii returns a double-quoted Go string literal representing s.
// The returned string uses Go escape sequences (\t, \n, \xFF, \u0100) for
// non-ASCII characters and non-printable characters as defined by `is_print`.
export function quote_to_ascii(s: string) -> string {
    return quote_with(s, '"', true, false)
}

// append_quote_to_ascii appends a double-quoted Go string literal representing s,
// as generated by `quote_to_ascii`, to dst and returns the extended buffer.
export function append_quote_to_ascii(dst: [byte], s: string) -> [byte] {
    return append_quoted_with(dst, s, '"', true, false)
}

// quote_to_graphic returns a double-quoted Go string literal representing s.
// The returned string leaves Unicode graphic characters, as defined by
// `is_graphic`, unchanged and uses Go escape sequences (\t, \n, \xFF, \u0100)
// for non-graphic characters.
export function quote_to_graphic(s: string) -> string {
    return quote_with(s, '"', false, true)
}

// append_quote_to_graphic appends a double-quoted Go string literal representing s,
// as generated by `quote_to_graphic`, to dst and returns the extended buffer.
export function append_quote_to_graphic(dst: [byte], s: string) -> [byte] {
    return append_quoted_with(dst, s, '"', false, true)
}

// quote_rune returns a single-quoted Go character literal representing the
// character. The returned string uses Go escape sequences (\t, \n, \xFF, \u0100)
// for control characters and non-printable characters as defined by `is_print`.
// If r is not a valid Unicode code point, it is interpreted as the Unicode
// replacement character U+FFFD.
export function quote_rune(r: character) -> string {
    return quote_rune_with(r, '\'', false, false)
}

// append_quote_rune appends a single-quoted Go character literal representing the character,
// as generated by `quote_rune`, to dst and returns the extended buffer.
export function append_quote_rune(dst: [byte], r: character) -> [byte] {
    return append_quoted_rune_with(dst, r, '\'', false, false)
}

// quote_rune_to_ascii returns a single-quoted Go character literal representing
// the character. The returned string uses Go escape sequences (\t, \n, \xFF,
// \u0100) for non-ASCII characters and non-printable characters as defined
// by `is_print`.
// If r is not a valid Unicode code point, it is interpreted as the Unicode
// replacement character U+FFFD.
export function quote_rune_to_ascii(r: character) -> string {
    return quote_rune_with(r, '\'', true, false)
}

// append_quote_rune_to_ascii appends a single-quoted Go character literal representing the character,
// as generated by `quote_rune_to_ascii`, to dst and returns the extended buffer.
export function append_quote_rune_to_ascii(dst: [byte], r: character) -> [byte] {
    return append_quoted_rune_with(dst, r, '\'', true, false)
}

// quote_rune_to_graphic returns a single-quoted Go character literal representing
// the character. If the character is not a Unicode graphic character,
// as defined by `is_graphic`, the returned string will use a Go escape sequence
// (\t, \n, \xFF, \u0100).
// If r is not a valid Unicode code point, it is interpreted as the Unicode
// replacement character U+FFFD.
export function quote_rune_to_graphic(r: character) -> string {
    return quote_rune_with(r, '\'', false, true)
}

// append_quote_rune_to_graphic appends a single-quoted Go character literal representing the character,
// as generated by `quote_rune_to_graphic`, to dst and returns the extended buffer.
export function append_quote_rune_to_graphic(dst: [byte], r: character) -> [byte] {
    return append_quoted_rune_with(dst, r, '\'', false, true)
}

// can_backquote reports whether the string s can be represented
// unchanged as a single-line backquoted string without control
// characters other than tab.
export function can_backquote(mutable s: string) -> boolean {
    while s.length() > 0 {
        let (r, wid) = utf8::decode_rune_in_string(s)
        s = s[wid..]
        if wid > 1 {
            if r == '\ufeff' {
                return false
            }
            continue
        }
        if r == utf8::RUNE_ERROR {
            return false
        }
        if (r < ' ' and r != '\t') or r == '`' or r == '\u007F' {
            return false
        }
    }
    return true
}

function unhex(b: byte) -> (character, boolean) {
    let v: character = '\0'
    let ok: boolean = false
    let c = b as character
    when {
        '0' <= c and c <= '9' => {
            return (c - '0', true)
        }
        'a' <= c and c <= 'f' => {
            return (c - 'a' + 10, true)
        }
        'A' <= c and c <= 'F' => {
            return (c - 'A' + 10, true)
        }
    }
    return (v, ok)
}

// unquote_char decodes the first character or byte in the escaped string
// or character literal represented by the string s.
// It returns four values:
// 1. value, the decoded Unicode code point or byte value;
// 2. multibyte, a boolean indicating whether the decoded character requires a multibyte UTF-8 representation;
// 3. tail, the remainder of the string after the character; and
// 4. an error that will be nil if the character is syntactically valid.
// The second argument, quote, specifies the type of literal being parsed
// and therefore which escaped quote character is permitted.
// If set to a single quote, it permits the sequence \' and disallows unescaped '.
// If set to a double quote, it permits \" and disallows unescaped ".
// If set to zero, it does not permit either escape and allows both quote characters to appear unescaped.
export function unquote_char(mutable s: string, quote: byte) -> (character, boolean, string, Error) {
    let mutable value: character = '\0'
    let mutable multibyte: boolean = false
    let mutable tail: string = ""
    let mutable err: Error = nil
    if s.length() == 0 {
        err = err_syntax
        return (value, multibyte, tail, err)
    }
    {
        let c = s[0]
        when {
            c == quote and (quote == '\'' or quote == '"') => {
                err = err_syntax
                return (value, multibyte, tail, err)
            }
            c >= utf8::RUNE_SELF => {
                let (r, size) = utf8::decode_rune_in_string(s)
                return (r, true, s[size..], nil)
            }
            c != '\\' => {
                return (s[0] as character, false, s[1..], nil)
            }
        }
    }
    if s.length() <= 1 {
        err = err_syntax
        return (value, multibyte, tail, err)
    }
    let c = s[1]
    s = s[2..]
    when c is {
        'a' => {
            value = '\a'
        }
        'b' => {
            value = '\b'
        }
        'f' => {
            value = '\f'
        }
        'n' => {
            value = '\n'
        }
        'r' => {
            value = '\r'
        }
        't' => {
            value = '\t'
        }
        'v' => {
            value = '\v'
        }
        'x' | 'u' | 'U' => {
            let mutable n = 0
            when c is {
                'x' => {
                    n = 2
                }
                'u' => {
                    n = 4
                }
                'U' => {
                    n = 8
                }
            }
            let mutable v: character = '\0'
            if s.length() < n {
                err = err_syntax
                return (value, multibyte, tail, err)
            }
            {
                let mutable j = 0
                while j < n {
                    let (x, ok) = unhex(s[j])
                    if not ok {
                        err = err_syntax
                        return (value, multibyte, tail, err)
                    }
                    v = (v << 4) | x
                    j += 1
                }
            }
            s = s[n..]
            if c == 'x' {
                value = v
                break
            }
            if not utf8::valid_rune(v) {
                err = err_syntax
                return (value, multibyte, tail, err)
            }
            value = v
            multibyte = true
        }
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
            let mutable v = (c as character) - '0'
            if s.length() < 2 {
                err = err_syntax
                return (value, multibyte, tail, err)
            }
            {
                let mutable j = 0
                while j < 2 {
                    let x = (s[j] as character) - '0'
                    if x < 0 or x > 7 {
                        err = err_syntax
                        return (value, multibyte, tail, err)
                    }
                    v = (v << 3) | x
                    j += 1
                }
            }
            s = s[2..]
            if v > 255 {
                err = err_syntax
                return (value, multibyte, tail, err)
            }
            value = v
        }
        '\\' => {
            value = '\\'
        }
        '\'' | '"' => {
            if c != quote {
                err = err_syntax
                return (value, multibyte, tail, err)
            }
            value = c as character
        }
        _ => {
            err = err_syntax
            return (value, multibyte, tail, err)
        }
    }
    tail = s
    return (value, multibyte, tail, err)
}

// quoted_prefix returns the quoted string (as understood by `unquote`) at the prefix of s.
// If s does not start with a valid quoted string, QuotedPrefix returns an error.
export function quoted_prefix(s: string) -> (string, Error) {
    let (out, _, err) = unquote_inner(s, false)
    return (out, err)
}

// unquote interprets s as a single-quoted, double-quoted,
// or backquoted Go string literal, returning the string value
// that s quotes.  (If s is single-quoted, it would be a Go
// character literal; Unquote returns the corresponding
// one-character string. For an empty character literal
// Unquote returns the empty string.)
export function unquote(s: string) -> (string, Error) {
    let (out, rem, err) = unquote_inner(s, true)
    if rem.length() > 0 {
        return ("", err_syntax)
    }
    return (out, err)
}

// unquote_inner parses a quoted string at the start of the input,
// returning the parsed prefix, the remaining suffix, and any parse errors.
// If unescape is true, the parsed prefix is unescaped,
// otherwise the input prefix is provided verbatim.
function unquote_inner(mutable in: string, unescape: boolean) -> (string, string, Error) {
    let mutable out: string = ""
    if in.length() < 2 {
        return ("", in, err_syntax)
    }
    let quote = in[0]
    let mutable end = index(in[1..], quote)
    if end < 0 {
        return ("", in, err_syntax)
    }
    end += 2
    when quote is {
        '`' => {
            when {
                not unescape => {
                    out = in[..<end]
                }
                not contains(in[..<end], '\r') => {
                    out = in["`".length()..<end - "`".length()]
                }
                _ => {
                    let mutable buf = ([byte])::with_capacity(end - "`".length() - "\r".length() - "`".length())
                    {
                        let mutable i = "`".length()
                        while i < end - "`".length() {
                            if in[i] != '\r' {
                                buf = buf.appending(in[i])
                            }
                            i += 1
                        }
                    }
                    out = buf as string
                }
            }
            return (out, in[end..], nil)
        }
        '"' | '\'' => {
            if not contains(in[..<end], '\\') and not contains(in[..<end], '\n') {
                let mutable valid: boolean = false
                when quote is {
                    '"' => {
                        valid = utf8::valid_string(in["\"".length()..<end - "\"".length()])
                    }
                    '\'' => {
                        let (r, n) = utf8::decode_rune_in_string(in["'".length()..<end - "'".length()])
                        valid = "'".length() + n + "'".length() == end and (r != utf8::RUNE_ERROR or n != 1)
                    }
                }
                if valid {
                    out = in[..<end]
                    if unescape {
                        out = out[1..<end - 1]
                    }
                    return (out, in[end..], nil)
                }
            }
            let mutable buf: [byte] = nil
            let in0 = in
            in = in[1..]
            if unescape {
                buf = ([byte])::with_capacity(3 * end / 2)
            }
            while in.length() > 0 and in[0] != quote {
                let (r, multibyte, rem, err) = unquote_char(in, quote)
                if in[0] == '\n' or err != nil {
                    return ("", in0, err_syntax)
                }
                in = rem
                if unescape {
                    if r < utf8::RUNE_SELF or not multibyte {
                        buf = buf.appending(r as byte)
                    } else {
                        buf = utf8::append_rune(buf, r)
                    }
                }
                if quote == '\'' {
                    break
                }
            }
            if not (in.length() > 0 and in[0] == quote) {
                return ("", in0, err_syntax)
            }
            in = in[1..]
            if unescape {
                return (buf as string, in, nil)
            }
            return (in0[..<in0.length() - in.length()], in, nil)
        }
        _ => {
            return ("", in, err_syntax)
        }
    }
}

// bsearch is semantically the same as [slices.BinarySearch] (without NaN checks)
// We copied this function because we can not import "slices" here.
function bsearch<S: [E], E: uint16 | uint32>(s: S, v: E) -> (integer, boolean) {
    let n = s.length()
    let mutable i = 0
    let mutable j = n
    while i < j {
        let h = i + ((j - i) >> 1)
        if s[h] < v {
            i = h + 1
        } else {
            j = h
        }
    }
    return (i, i < n and s[i] == v)
}

// is_print reports whether the character is defined as printable by Go, with
// the same definition as [unicode.IsPrint]: letters, numbers, punctuation,
// symbols and ASCII space.
export function is_print(mutable r: character) -> boolean {
    if r <= 0xFF {
        if 0x20 <= r and r <= 0x7E {
            return true
        }
        if 0xA1 <= r and r <= 0xFF {
            return r != 0xAD
        }
        return false
    }
    if 0 <= r and r < 1 << 16 {
        let rr = r as uint16
        let is_print = is_print16
        let is_not_print = is_not_print16
        let (i, _) = bsearch(is_print, rr)
        if i >= is_print.length() or rr < is_print[i & ~1] or is_print[i | 1] < rr {
            return false
        }
        let (_, found) = bsearch(is_not_print, rr)
        return not found
    }
    let rr = r as uint32
    let is_print = is_print32
    let is_not_print = is_not_print32
    let (i, _) = bsearch(is_print, rr)
    if i >= is_print.length() or rr < is_print[i & ~1] or is_print[i | 1] < rr {
        return false
    }
    if r >= 0x20000 {
        return true
    }
    r -= 0x10000
    let (_, found) = bsearch(is_not_print, r as uint16)
    return not found
}

// is_graphic reports whether the character is defined as a Graphic by Unicode. Such
// characters include letters, marks, numbers, punctuation, symbols, and
// spaces, from categories L, M, N, P, S, and Zs.
export function is_graphic(r: character) -> boolean {
    if is_print(r) {
        return true
    }
    return is_in_graphic_list(r)
}

// is_in_graphic_list reports whether the character is in the isGraphic list. This separation
// from IsGraphic allows quoteWith to avoid two calls to IsPrint.
// Should be called only if IsPrint fails.
function is_in_graphic_list(r: character) -> boolean {
    if r > 0xFFFF {
        return false
    }
    let (_, found) = bsearch(is_graphic_inner, r as uint16)
    return found
}

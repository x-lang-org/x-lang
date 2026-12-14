// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/css.go
module template

import bytes
import fmt
import strings
import unicode
import unicode.utf8

// ends_with_css_keyword reports whether b ends with an ident that
// case-insensitively matches the lower-case kw.
function ends_with_css_keyword(b: [byte], kw: string) -> boolean {
    let i = b.length() - kw.length()
    if i < 0 {
        return false
    }
    if i != 0 {
        let (r, _) = utf8::decode_last_rune(b[..<i])
        if is_css_nmchar(r) {
            return false
        }
    }
    return bytes::to_lower(b[i..]) as string == kw
}

// is_css_nmchar reports whether character is allowed anywhere in a CSS identifier.
function is_css_nmchar(r: character) -> boolean {
    return ('a' <= r and r <= 'z') or ('A' <= r and r <= 'Z') or ('0' <= r and r <= '9') or r == '-' or r == '_' or (0x80 <= r and r <= 0xd7ff) or (0xe000 <= r and r <= 0xfffd) or (0x10000 <= r and r <= 0x10ffff)
}

// decode_css decodes CSS3 escapes given a sequence of stringchars.
// If there is no change, it returns the input, otherwise it returns a slice
// backed by a new array.
// https://www.w3.org/TR/css3-syntax/#SUBTOK-stringchar defines stringchar.
function decode_css(mutable s: [byte]) -> [byte] {
    let i = bytes::index_byte(s, '\\')
    if i == -1 {
        return s
    }
    let mutable b = ([byte])::with_capacity(s.length())
    while s.length() != 0 {
        let mutable i = bytes::index_byte(s, '\\')
        if i == -1 {
            i = s.length()
        }
        (b, s) = (b.extend(s[..<i]), s[i..])
        if s.length() < 2 {
            break
        }
        if is_hex(s[1]) {
            let mutable j = 2
            while j < s.length() and j < 7 and is_hex(s[j]) {
                j += 1
            }
            let mutable r = hex_decode(s[1..<j])
            if r > unicode::MAX_RUNE {
                (r, j) = (r / 16, j - 1)
            }
            let n = utf8::encode_rune(b[b.length()..<b.capacity()], r)
            (b, s) = (b[..<b.length() + n], skip_css_space(s[j..]))
        } else {
            let (_, n) = utf8::decode_rune(s[1..])
            (b, s) = (b.extend(s[1..<1 + n]), s[1 + n..])
        }
    }
    return b
}

// is_hex reports whether the given character is a hex digit.
function is_hex(c: byte) -> boolean {
    return ('0' <= c and c <= '9') or ('a' <= c and c <= 'f') or ('A' <= c and c <= 'F')
}

// hex_decode decodes a short hex digit sequence: "10" -> 16.
function hex_decode(s: [byte]) -> character {
    let mutable n = '\x00'
    for c in s {
        n <<= 4
        when {
            '0' <= c and c <= '9' => {
                n |= (c - '0') as character
            }
            'a' <= c and c <= 'f' => {
                n |= ((c - 'a') as character) + 10
            }
            'A' <= c and c <= 'F' => {
                n |= ((c - 'A') as character) + 10
            }
            _ => {
                panic(fmt::sprintf("Bad hex digit in %q", s))
            }
        }
    }
    return n
}

// skip_css_space returns a suffix of c, skipping over a single space.
function skip_css_space(c: [byte]) -> [byte] {
    if c.length() == 0 {
        return c
    }
    when c[0] is {
        '\t' | '\n' | '\f' | ' ' => {
            return c[1..]
        }
        '\r' => {
            if c.length() >= 2 and c[1] == '\n' {
                return c[2..]
            }
            return c[1..]
        }
    }
    return c
}

// is_css_space reports whether b is a CSS space char as defined in wc.
function is_css_space(b: byte) -> boolean {
    when b is {
        '\t' | '\n' | '\f' | '\r' | ' ' => {
            return true
        }
    }
    return false
}

// css_escaper escapes HTML and CSS special characters using \<hex>+ escapes.
function css_escaper(args: [any]...) -> string {
    let (s, _) = stringify(args...)
    let mutable b = strings::Builder {}
    let mutable r = 0 as character
    let mutable w = 0
    let mutable written = 0
    {
        let mutable i = 0
        while i < s.length() {
            (r, w) = utf8::decode_rune_in_string(s[i..])
            let mutable repl: string = ""
            when {
                r as integer < css_replacement_table.length() and css_replacement_table[r] != "" => {
                    repl = css_replacement_table[r]
                }
                _ => {
                    i += w
                    continue
                }
            }
            if written == 0 {
                b.grow(s.length())
            }
            b.write_string(s[written..<i])
            b.write_string(repl)
            written = i + w
            if repl != "\\\\" and (written == s.length() or is_hex(s[written]) or is_css_space(s[written])) {
                b.write_byte(' ')
            }
            i += w
        }
    }
    if written == 0 {
        return s
    }
    b.write_string(s[written..])
    return b.string()
}

let css_replacement_table = [
    "\\0", "", "", "", "", "", "", "", "", "\\9", "\\a", "", "\\c", "\\d", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "\\22", "", "", "", "\\26",
    "\\27", "\\28", "\\29", "", "\\2b", "", "", "", "\\2f", "", "", "", "", "", "", "", "", "",
    "", "\\3a", "\\3b", "\\3c", "", "\\3e", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "\\\\", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "\\7b", "", "\\7d"
]

let expression_bytes = "expression" as [byte]

let moz_binding_bytes = "mozbinding" as [byte]

// css_value_filter allows innocuous CSS values in the output including CSS
// quantities (10px or 25%), ID or class literals (#foo, .bar), keyword values
// (inherit, blue), and colors (#888).
// It filters out unsafe values, such as those that affect token boundaries,
// and anything that might execute scripts.
function css_value_filter(args: [any]...) -> string {
    let (s, t) = stringify(args...)
    if t == CONTENT_TYPE_CSS {
        return s
    }
    let b = decode_css(s as [byte])
    let mutable id = ([byte])::with_capacity(64)
    for (i, c) in b {
        when c is {
            0 | '"' | '\'' | '(' | ')' | '/' | ';' | '@' | '[' | '\\' | ']' | '`' | '{' | '}' | '<' | '>' => {
                return FILTER_FAILSAFE
            }
            '-' => {
                if i != 0 and b[i - 1] == '-' {
                    return FILTER_FAILSAFE
                }
            }
            _ => {
                if c < utf8::RUNE_SELF and is_css_nmchar(c as character) {
                    id = id.appending(c)
                }
            }
        }
    }
    id = bytes::to_lower(id)
    if bytes::contains(id, expression_bytes) or bytes::contains(id, moz_binding_bytes) {
        return FILTER_FAILSAFE
    }
    return b as string
}

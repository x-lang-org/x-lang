// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/url.go
module template

import fmt
import strings

// url_filter returns its input unless it contains an unsafe scheme in which
// case it defangs the entire URL.
// Schemes that cause unintended side effects that are irreversible without user
// interaction are considered unsafe. For example, clicking on a "javascript:"
// link can immediately trigger JavaScript code execution.
// This filter conservatively assumes that all schemes other than the following
// are unsafe:
// - http:   Navigates to a new website, and may open a new window or tab.
// These side effects can be reversed by navigating back to the
// previous website, or closing the window or tab. No irreversible
// changes will take place without further user interaction with
// the new website.
// - https:  Same as http.
// - mailto: Opens an email program and starts a new draft. This side effect
// is not irreversible until the user explicitly clicks send; it
// can be undone by closing the email program.
// To allow URLs containing other schemes to bypass this filter, developers must
// explicitly indicate that such a URL is expected and safe by encapsulating it
// in a template.URL value.
function url_filter(args: [any]...) -> string {
    let (s, t) = stringify(args...)
    if t == CONTENT_TYPE_URL {
        return s
    }
    if not is_safe_url(s) {
        return "#" + FILTER_FAILSAFE
    }
    return s
}

// is_safe_url is true if s is a relative URL or if URL has a protocol in
// (http, https, mailto).
function is_safe_url(s: string) -> boolean {
    {
        let (protocol, _, ok) = strings::cut(s, ":")
        if ok and not strings::contains(protocol, "/") {
            if not strings::equal_fold(protocol, "http") and not strings::equal_fold(protocol, "https") and not strings::equal_fold(protocol, "mailto") {
                return false
            }
        }
    }
    return true
}

// url_escaper produces an output that can be embedded in a URL query.
// The output can be embedded in an HTML attribute without further escaping.
function url_escaper(args: [any]...) -> string {
    return url_processor(false, args...)
}

// url_normalizer normalizes URL content so it can be embedded in a quote-delimited
// string or parenthesis delimited url(...).
// The normalizer does not encode all HTML specials. Specifically, it does not
// encode '&' so correct embedding in an HTML attribute requires escaping of
// '&' to '&amp;'.
function url_normalizer(args: [any]...) -> string {
    return url_processor(true, args...)
}

// url_processor normalizes (when norm is true) or escapes its input to produce
// a valid hierarchical or opaque URL part.
function url_processor(mutable norm: boolean, args: [any]...) -> string {
    let (s, t) = stringify(args...)
    if t == CONTENT_TYPE_URL {
        norm = true
    }
    let mutable b = strings::Builder {}
    if process_url_onto(s, norm, &b) {
        return b.string()
    }
    return s
}

// process_url_onto appends a normalized URL corresponding to its input to b
// and reports whether the appended content differs from s.
function process_url_onto(s: string, norm: boolean, mutable b: &strings::Builder) -> boolean {
    b.grow(s.length() + 16)
    let mutable written = 0
    {
        let mutable i = 0
        let n = s.length()
        while i < n {
            let c = s[i]
            when c is {
                '!' | '#' | '$' | '&' | '*' | '+' | ',' | '/' | ':' | ';' | '=' | '?' | '@' | '[' | ']' => {
                    if norm {
                        i += 1
                        continue
                    }
                }
                '-' | '.' | '_' | '~' => {
                    i += 1
                    continue
                }
                '%' => {
                    if norm and i + 2 < s.length() and is_hex(s[i + 1]) and is_hex(s[i + 2]) {
                        i += 1
                        continue
                    }
                }
                _ => {
                    if 'a' <= c and c <= 'z' {
                        i += 1
                        continue
                    }
                    if 'A' <= c and c <= 'Z' {
                        i += 1
                        continue
                    }
                    if '0' <= c and c <= '9' {
                        i += 1
                        continue
                    }
                }
            }
            b.write_string(s[written..<i])
            fmt::fprintf(b, "%%%02x", c)
            written = i + 1
            i += 1
        }
    }
    b.write_string(s[written..])
    return written != 0
}

// Filters and normalizes srcset values which are comma separated
// URLs followed by metadata.
function srcset_filter_and_escaper(args: [any]...) -> string {
    let (mutable s, t) = stringify(args...)
    when t is {
        CONTENT_TYPE_SRCSET => {
            return s
        }
        CONTENT_TYPE_URL => {
            let mutable b = strings::Builder {}
            if process_url_onto(s, true, &b) {
                s = b.string()
            }
            return strings::replace_all(s, ",", "%2c")
        }
    }
    let mutable b = strings::Builder {}
    let mutable written = 0
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == ',' {
                filter_srcset_element(s, written, i, &b)
                b.write_string(",")
                written = i + 1
            }
            i += 1
        }
    }
    filter_srcset_element(s, written, s.length(), &b)
    return b.string()
}

// Derived from https://play.golang.org/p/Dhmj7FORT5
const HTML_SPACE_AND_ASCII_ALNUM_BYTES = "\x00\x36\x00\x00\x01\x00\xff\x03\xfe\xff\xff\x07\xfe\xff\xff\x07"

// is_html_space is true iff c is a whitespace character per
// https://infra.spec.whatwg.org/#ascii-whitespace
function is_html_space(c: byte) -> boolean {
    return c <= 0x20 and 0 != HTML_SPACE_AND_ASCII_ALNUM_BYTES[c >> 3] & (1 << ((c & 0x7) as uint))
}

function is_html_space_or_ascii_alnum(c: byte) -> boolean {
    return c < 0x80 and 0 != HTML_SPACE_AND_ASCII_ALNUM_BYTES[c >> 3] & (1 << ((c & 0x7) as uint))
}

function filter_srcset_element(s: string, left: integer, right: integer, mutable b: &strings::Builder) {
    let mutable start = left
    while start < right and is_html_space(s[start]) {
        start += 1
    }
    let mutable end = right
    {
        let mutable i = start
        while i < right {
            if is_html_space(s[i]) {
                end = i
                break
            }
            i += 1
        }
    }
    {
        let url = s[start..<end]
        if is_safe_url(url) {
            let mutable metadata_ok = true
            {
                let mutable i = end
                while i < right {
                    if not is_html_space_or_ascii_alnum(s[i]) {
                        metadata_ok = false
                        break
                    }
                    i += 1
                }
            }
            if metadata_ok {
                b.write_string(s[left..<start])
                process_url_onto(url, true, b)
                b.write_string(s[end..<right])
                return
            }
        }
    }
    b.write_string("#")
    b.write_string(FILTER_FAILSAFE)
}

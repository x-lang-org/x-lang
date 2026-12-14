// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/synopsis.go
module doc

import go.doc.comment
import strings
import unicode

// first_sentence returns the first sentence in s.
// The sentence ends after the first period followed by space and
// not preceded by exactly one uppercase letter.
function first_sentence(s: string) -> string {
    let mutable ppp: character = '\0'
    let mutable pp: character = '\0'
    let mutable p: character = '\0'
    for (i, q) in s {
        if q == '\n' or q == '\r' or q == '\t' {
            q = ' '
        }
        if q == ' ' and p == '.' and (not unicode::is_upper(pp) or unicode::is_upper(ppp)) {
            return s[..<i]
        }
        if p == '。' or p == '．' {
            return s[..<i]
        }
        (ppp, pp, p) = (pp, p, q)
    }
    return s
}

// synopsis returns a cleaned version of the first sentence in text.
// Deprecated: New programs should use `Package.synopsis` instead,
// which handles links in text properly.
export function synopsis(text: string) -> string {
    let mutable p = Package {}
    return p.synopsis(text)
}

// illegal_prefixes is a list of lower-case prefixes that identify
// a comment as not being a doc comment.
// This helps to avoid misinterpreting the common mistake
// of a copyright notice immediately before a package statement
// as being a doc comment.
export let illegal_prefixes = ["copyright", "all rights", "author"]

// Package.synopsis returns a cleaned version of the first sentence in text.
// That sentence ends after the first period followed by space and not
// preceded by exactly one uppercase letter, or at the first paragraph break.
// The result string has no \n, \r, or \t characters and uses only single
// spaces between words. If text starts with any of the `illegal_prefixes`,
// the result is the empty string.
export function (mutable p: &Package).synopsis(mutable text: string) -> string {
    text = first_sentence(text)
    let lower = strings::to_lower(text)
    for prefix in illegal_prefixes {
        if strings::has_prefix(lower, prefix) {
            return ""
        }
    }
    let mutable pr = p.printer()
    pr.text_width = -1
    let mutable d = p.parser().parse(text)
    if d.content.length() == 0 {
        return ""
    }
    {
        let (_, ok) = try_as<&comment::Paragraph>(d.content[0])
        if not ok {
            return ""
        }
    }
    d.content = d.content[..<1]
    return strings::trim_space(pr.text(d) as string)
}

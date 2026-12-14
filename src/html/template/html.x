// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/html.go
module template

import bytes
import fmt
import strings
import unicode.utf8

// html_nospace_escaper escapes for inclusion in unquoted attribute values.
function html_nospace_escaper(args: [any]...) -> string {
    let (s, t) = stringify(args...)
    if s == "" {
        return FILTER_FAILSAFE
    }
    if t == CONTENT_TYPE_HTML {
        return html_replacer(strip_tags(s), html_nospace_norm_replacement_table, false)
    }
    return html_replacer(s, html_nospace_replacement_table, false)
}

// attr_escaper escapes for inclusion in quoted attribute values.
function attr_escaper(args: [any]...) -> string {
    let (s, t) = stringify(args...)
    if t == CONTENT_TYPE_HTML {
        return html_replacer(strip_tags(s), html_norm_replacement_table, true)
    }
    return html_replacer(s, html_replacement_table, true)
}

// rcdata_escaper escapes for inclusion in an RCDATA element body.
function rcdata_escaper(args: [any]...) -> string {
    let (s, t) = stringify(args...)
    if t == CONTENT_TYPE_HTML {
        return html_replacer(s, html_norm_replacement_table, true)
    }
    return html_replacer(s, html_replacement_table, true)
}

// html_escaper_inner escapes for inclusion in HTML text.
function html_escaper_inner(args: [any]...) -> string {
    let (s, t) = stringify(args...)
    if t == CONTENT_TYPE_HTML {
        return s
    }
    return html_replacer(s, html_replacement_table, true)
}

// html_replacement_table contains the characters that need to be escaped
// inside a quoted attribute value or in a text node.
let html_replacement_table = [
    "\uFFFD", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "&#34;", "", "", "", "&amp;", "&#39;",
    "", "", "", "&#43;", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "&lt;", "", "&gt;"
]

// html_norm_replacement_table is like htmlReplacementTable but without '&' to
// avoid over-encoding existing entities.
let html_norm_replacement_table = [
    "\uFFFD", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "&#34;", "", "", "", "", "&#39;", "",
    "", "", "&#43;", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "&lt;",
    "", "&gt;"
]

// html_nospace_replacement_table contains the characters that need to be escaped
// inside an unquoted attribute value.
// The set of characters escaped is the union of the HTML specials and
// those determined by running the JS below in browsers:
// <div id=d></div>
// <script>(function () {
// var a = [], d = document.getElementById("d"), i, c, s;
// for (i = 0; i < 0x10000; ++i) {
// c = String.fromCharCode(i);
// d.innerHTML = "<span title=" + c + "lt" + c + "></span>"
// s = d.getElementsByTagName("SPAN")[0];
// if (!s || s.title !== c + "lt" + c) { a.push(i.toString(16)); }
// }
// document.write(a.join(", "));
// })()</script>
let html_nospace_replacement_table = [
    "&#xfffd;", "", "", "", "", "", "", "", "", "&#9;", "&#10;", "&#11;", "&#12;", "&#13;", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "&#32;", "", "&#34;",
    "", "", "", "&amp;", "&#39;", "", "", "", "&#43;", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "&lt;", "&#61;", "&gt;", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "&#96;"
]

// html_nospace_norm_replacement_table is like htmlNospaceReplacementTable but
// without '&' to avoid over-encoding existing entities.
let html_nospace_norm_replacement_table = [
    "&#xfffd;", "", "", "", "", "", "", "", "", "&#9;", "&#10;", "&#11;", "&#12;", "&#13;", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "&#32;", "", "&#34;",
    "", "", "", "", "&#39;", "", "", "", "&#43;", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "&lt;", "&#61;", "&gt;", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "&#96;"
]

// html_replacer returns s with characters replaced according to replacementTable
// and when badRunes is true, certain bad characters are allowed through unescaped.
function html_replacer(s: string, replacement_table: [string], bad_runes: boolean) -> string {
    let mutable written = 0
    let mutable b = &strings::Builder {}
    let mutable r = 0 as character
    let mutable w = 0
    {
        let mutable i = 0
        while i < s.length() {
            (r, w) = utf8::decode_rune_in_string(s[i..])
            if r as integer < replacement_table.length() {
                {
                    let repl = replacement_table[r]
                    if repl.length() != 0 {
                        if written == 0 {
                            b.grow(s.length())
                        }
                        b.write_string(s[written..<i])
                        b.write_string(repl)
                        written = i + w
                    }
                }
            } else if bad_runes {
            } else if (0xfdd0 <= r and r <= 0xfdef) or (0xfff0 <= r and r <= 0xffff) {
                if written == 0 {
                    b.grow(s.length())
                }
                fmt::fprintf(b, "%s&#x%x;", s[written..<i], r)
                written = i + w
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

// strip_tags takes a snippet of HTML and returns only the text content.
// For example, `<b>&iexcl;Hi!</b> <script>...</script>` -> `&iexcl;Hi! `.
function strip_tags(html: string) -> string {
    let mutable b = strings::Builder {}
    let s = html as [byte]
    let mutable c = Context {}
    let mutable i = 0
    let mutable all_text = true
    while i != s.length() {
        if c.delim == DELIM_NONE {
            let mutable st = c.state
            if c.element != ELEMENT_NONE and not is_in_tag(st) {
                st = STATE_RCDATA
            }
            let (d, nread) = transition_func[st](c, s[i..])
            let i1 = i + nread
            if c.state == STATE_TEXT or c.state == STATE_RCDATA {
                let mutable j = i1
                if d.state != c.state {
                    {
                        let mutable j1 = j - 1
                        while j1 >= i {
                            if s[j1] == '<' {
                                j = j1
                                break
                            }
                            j1 -= 1
                        }
                    }
                }
                b.write(s[i..<j])
            } else {
                all_text = false
            }
            (c, i) = (d, i1)
            continue
        }
        let mutable i1 = i + bytes::index_any(s[i..], delim_ends[c.delim])
        if i1 < i {
            break
        }
        if c.delim != DELIM_SPACE_OR_TAG_END {
            i1 += 1
        }
        (c, i) = (Context { state: STATE_TAG, element: c.element }, i1)
    }
    if all_text {
        return html
    } else if c.state == STATE_TEXT or c.state == STATE_RCDATA {
        b.write(s[i..])
    }
    return b.string()
}

// html_name_filter accepts valid parts of an HTML attribute or tag name or
// a known-safe HTML attribute.
function html_name_filter(args: [any]...) -> string {
    let (mutable s, t) = stringify(args...)
    if t == CONTENT_TYPE_HTML_ATTR {
        return s
    }
    if s.length() == 0 {
        return FILTER_FAILSAFE
    }
    s = strings::to_lower(s)
    {
        let t = attr_type(s)
        if t != CONTENT_TYPE_PLAIN {
            return FILTER_FAILSAFE
        }
    }
    for r in s {
        when {
            '0' <= r and r <= '9' => {
            }
            'a' <= r and r <= 'z' => {
            }
            _ => {
                return FILTER_FAILSAFE
            }
        }
    }
    return s
}

// comment_escaper returns the empty string regardless of input.
// Comment content does not correspond to any parsed structure or
// human-readable content, so the simplest and most secure policy is to drop
// content interpolated into comments.
// This approach is equally valid whether or not static comment content is
// removed from the template.
function comment_escaper(args: [any]...) -> string {
    return ""
}

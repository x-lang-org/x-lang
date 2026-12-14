// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/html.go
module markdown

import bytes
import strconv
import strings
import unicode

export struct HTMLBlock {
    export position: Position,
    export text: [string],
}

export function (self_recv: HTMLBlock).pos() -> Position {
    return self_recv.position.pos()
}

export function (b: &HTMLBlock).print_html(mutable buf: &bytes::Buffer) {
    for s in b.text {
        buf.write_string(s)
        buf.write_string("\n")
    }
}

function (mutable b: &HTMLBlock).print_markdown(mutable buf: &bytes::Buffer, s: MdState) {
    if s.prefix1 != "" {
        buf.write_string(s.prefix1)
    } else {
        buf.write_string(s.prefix)
    }
    b.print_html(buf)
}

struct HtmlBuilder {
    end_blank: boolean,
    text: [string],
    end_func: (string) -> boolean,
}

function (mutable c: &HtmlBuilder).extend(p: &ParseState, mutable s: Line) -> (Line, boolean) {
    if c.end_blank and s.is_blank() {
        return (s, false)
    }
    let t = s.string()
    c.text = c.text.appending(t)
    if c.end_func != nil and c.end_func(t) {
        return (Line {}, false)
    }
    return (Line {}, true)
}

function (c: &HtmlBuilder).build(p: BuildState) -> Block {
    return &HTMLBlock { position: p.pos(), text: c.text }
}

function new_html(mutable p: &ParseState, s: Line) -> (Line, boolean) {
    let mutable peek = s
    if p.start_html(&peek) {
        return (Line {}, true)
    }
    return (s, false)
}

function (mutable p: &ParseState).start_html(mutable s: &Line) -> boolean {
    let mutable tt = *s
    tt.trim_space(0, 3, false)
    if tt.peek() != '<' {
        return false
    }
    let t = tt.string()
    let mutable end: string = ""
    when {
        strings::has_prefix(t, "<!--") => {
            end = "-->"
        }
        strings::has_prefix(t, "<?") => {
            end = "?>"
        }
        strings::has_prefix(t, "<![CDATA[") => {
            end = "]]>"
        }
        strings::has_prefix(t, "<!") and t.length() >= 3 and is_letter(t[2]) => {
            if 'a' <= t[2] and t[2] <= 'z' {
                p.corner = true
            }
            end = ">"
        }
    }
    if end != "" {
        let mutable b = &HtmlBuilder { end_func: function(s: string) -> boolean {
            return strings::contains(s, end)
        } }
        p.add_block(b)
        b.text = b.text.appending(s.string())
        if b.end_func(t) {
            p.close_block()
        }
        return true
    }
    let mutable i = 1
    if i < t.length() and t[i] == '/' {
        i += 1
    }
    let mutable buf = ([byte])::with_capacity(16)
    while i < t.length() and buf.length() < 16 {
        let mutable c = t[i]
        if 'A' <= c and c <= 'Z' {
            c += 'a' - 'A'
        }
        if not ('a' <= c and c <= 'z') and not ('0' <= c and c <= '9') {
            break
        }
        buf = buf.appending(c)
        i += 1
    }
    let mutable sep: byte = 0
    if i < t.length() {
        when t[i] is {
            ' ' | '\t' | '>' => {
                sep = t[i]
            }
            '/' => {
                if i + 1 >= t.length() or t[i + 1] != '>' {
                    jump 'next
                }
            }
            _ => {
                jump 'next
            }
        }
    }
    if buf.length() == 0 {
        jump 'next
    }
    {
        let c = buf[0]
        let mutable ok: boolean = false
        for name in html_tags {
            if name[0] == c and name.length() == buf.length() and name == buf as string {
                if sep == '\t' {
                    p.corner = true
                }
                ok = true
                break
            }
        }
        if not ok {
            jump 'next
        }
    }
    {
        let mutable b = &HtmlBuilder { end_blank: true }
        p.add_block(b)
        b.text = b.text.appending(s.string())
        return true
    }
    label 'next:
    if t.length() > 1 and t[1] != '/' and (i >= t.length() or t[i] == ' ' or t[i] == '\t' or t[i] == '>') {
        when buf as string is {
            "pre" | "script" | "style" | "textarea" => {
                let mutable b = &HtmlBuilder { end_func: has_end_pre }
                p.add_block(b)
                b.text = b.text.appending(s.string())
                if has_end_pre(t) {
                    p.close_block()
                }
                return true
            }
        }
    }
    if p.para() == nil {
        {
            let (_, e, ok) = parse_html_open_tag(p, t, 0)
            if ok and skip_space(t, e) == t.length() {
                if e != t.length() {
                    p.corner = true
                }
                let mutable b = &HtmlBuilder { end_blank: true }
                p.add_block(b)
                b.text = b.text.appending(s.string())
                return true
            }
        }
        {
            let (_, e, ok) = parse_html_closing_tag(p, t, 0)
            if ok and skip_space(t, e) == t.length() {
                let mutable b = &HtmlBuilder { end_blank: true }
                p.add_block(b)
                b.text = b.text.appending(s.string())
                return true
            }
        }
    }
    return false
}

function has_end_pre(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == '<' and i + 1 < s.length() and s[i + 1] == '/' {
                let mutable buf = ([byte])::with_capacity(8)
                {
                    i += 2
                    while i < s.length() and buf.length() < 8 {
                        let mutable c = s[i]
                        if 'A' <= c and c <= 'Z' {
                            c += 'a' - 'A'
                        }
                        if c < 'a' or 'z' < c {
                            break
                        }
                        buf = buf.appending(c)
                        i += 1
                    }
                }
                if i < s.length() and s[i] == '>' {
                    when buf as string is {
                        "pre" | "script" | "style" | "textarea" => {
                            return true
                        }
                    }
                }
            }
            i += 1
        }
    }
    return false
}

function parse_html_tag(p: &ParseState, s: string, i: integer) -> (Inline, integer, boolean) {
    if i + 3 <= s.length() and s[i] == '<' {
        when s[i + 1] is {
            '/' => {
                return parse_html_closing_tag(p, s, i)
            }
            '!' => {
                when s[i + 2] is {
                    '-' => {
                        return parse_html_comment(s, i)
                    }
                    '[' => {
                        return parse_htmlcdata(s, i)
                    }
                    _ => {
                        return parse_html_decl(p, s, i)
                    }
                }
            }
            '?' => {
                return parse_html_proc_inst(s, i)
            }
            _ => {
                return parse_html_open_tag(p, s, i)
            }
        }
    }
    return (nil, 0, false)
}

function parse_html_open_tag(mutable p: &ParseState, s: string, i: integer) -> (Inline, integer, boolean) {
    if i >= s.length() or s[i] != '<' {
        return (nil, 0, false)
    }
    {
        let (name, mutable j, ok) = parse_tag_name(s, i + 1)
        if ok {
            when name is {
                "pre" | "script" | "style" | "textarea" => {
                    p.corner = true
                }
            }
            loop {
                if j >= s.length() or (s[j] != ' ' and s[j] != '\t' and s[j] != '\n' and s[j] != '/' and s[j] != '>') {
                    return (nil, 0, false)
                }
                let (_, k, ok) = parse_attr(p, s, j)
                if not ok {
                    break
                }
                j = k
            }
            let k = skip_space(s, j)
            if k != j {
                p.corner = true
            }
            j = k
            if j < s.length() and s[j] == '/' {
                j += 1
            }
            if j < s.length() and s[j] == '>' {
                return (&HTMLTag { text: s[i..<j + 1] }, j + 1, true)
            }
        }
    }
    return (nil, 0, false)
}

function parse_html_closing_tag(mutable p: &ParseState, s: string, i: integer) -> (Inline, integer, boolean) {
    if i + 2 >= s.length() or s[i] != '<' or s[i + 1] != '/' {
        return (nil, 0, false)
    }
    if skip_space(s, i + 2) != i + 2 {
        p.corner = true
    }
    {
        let (_, mutable j, ok) = parse_tag_name(s, i + 2)
        if ok {
            j = skip_space(s, j)
            if j < s.length() and s[j] == '>' {
                return (&HTMLTag { text: s[i..<j + 1] }, j + 1, true)
            }
        }
    }
    return (nil, 0, false)
}

function parse_tag_name(s: string, i: integer) -> (string, integer, boolean) {
    if i < s.length() and is_letter(s[i]) {
        let mutable j = i + 1
        while j < s.length() and is_ldh(s[j]) {
            j += 1
        }
        return (s[i..<j], j, true)
    }
    return ("", 0, false)
}

function parse_attr(p: &ParseState, s: string, mutable i: integer) -> (string, integer, boolean) {
    i = skip_space(s, i)
    {
        let (_, mutable j, ok) = parse_attr_name(s, i)
        if ok {
            {
                let (_, k, ok) = parse_attr_value_spec(p, s, j)
                if ok {
                    j = k
                }
            }
            return (s[i..<j], j, true)
        }
    }
    return ("", 0, false)
}

function parse_attr_name(s: string, i: integer) -> (string, integer, boolean) {
    if i + 1 < s.length() and (is_letter(s[i]) or s[i] == '_' or s[i] == ':') {
        let mutable j = i + 1
        while j < s.length() and (is_ldh(s[j]) or s[j] == '_' or s[j] == '.' or s[j] == ':') {
            j += 1
        }
        return (s[i..<j], j, true)
    }
    return ("", 0, false)
}

function parse_attr_value_spec(mutable p: &ParseState, s: string, mutable i: integer) -> (string, integer, boolean) {
    i = skip_space(s, i)
    if i + 1 < s.length() and s[i] == '=' {
        i = skip_space(s, i + 1)
        {
            let (_, j, ok) = parse_attr_value(s, i)
            if ok {
                p.corner = p.corner or strings::contains(s[i..<j], "\ufffd")
                return (s[i..<j], j, true)
            }
        }
    }
    return ("", 0, false)
}

function parse_attr_value(s: string, i: integer) -> (string, integer, boolean) {
    if i < s.length() and (s[i] == '\'' or s[i] == '"') {
        {
            let j = strings::index_byte(s[i + 1..], s[i])
            if j >= 0 {
                let end = i + 1 + j + 1
                return (s[i..<end], end, true)
            }
        }
    }
    let mutable j = i
    while j < s.length() and strings::index_byte(" \t\n\"'=<>`", s[j]) < 0 {
        j += 1
    }
    if j > i {
        return (s[i..<j], j, true)
    }
    return ("", 0, false)
}

function parse_html_comment(s: string, i: integer) -> (Inline, integer, boolean) {
    if not strings::has_prefix(s[i..], "<!-->") and not strings::has_prefix(s[i..], "<!--->") {
        {
            let (x, end, ok) = parse_html_marker(s, i, "<!--", "-->")
            if ok {
                {
                    let t = (assert_as<&HTMLTag>(x)).text
                    if not strings::contains(t["<!--".length()..<t.length() - "->".length()], "--") {
                        return (x, end, ok)
                    }
                }
            }
        }
    }
    return (nil, 0, false)
}

function parse_htmlcdata(s: string, i: integer) -> (Inline, integer, boolean) {
    return parse_html_marker(s, i, "<![CDATA[", "]]>")
}

function parse_html_decl(mutable p: &ParseState, s: string, i: integer) -> (Inline, integer, boolean) {
    if i + 2 < s.length() and is_letter(s[i + 2]) {
        if 'a' <= s[i + 2] and s[i + 2] <= 'z' {
            p.corner = true
        }
        return parse_html_marker(s, i, "<!", ">")
    }
    return (nil, 0, false)
}

function parse_html_proc_inst(s: string, i: integer) -> (Inline, integer, boolean) {
    return parse_html_marker(s, i, "<?", "?>")
}

function parse_html_marker(s: string, i: integer, prefix: string, suffix: string) -> (Inline, integer, boolean) {
    if strings::has_prefix(s[i..], prefix) {
        {
            let j = strings::index(s[i + prefix.length()..], suffix)
            if j >= 0 {
                let end = i + prefix.length() + j + suffix.length()
                return (&HTMLTag { text: s[i..<end] }, end, true)
            }
        }
    }
    return (nil, 0, false)
}

function parse_html_entity(_: &ParseState, s: string, mutable i: integer) -> (Inline, integer, integer, boolean) {
    let start = i
    if i + 1 < s.length() and s[i + 1] == '#' {
        i += 2
        let mutable r: integer = 0
        let mutable end: integer = 0
        if i < s.length() and (s[i] == 'x' or s[i] == 'X') {
            i += 1
            let mutable j = i
            while j < s.length() and is_hex_digit(s[j]) {
                j += 1
            }
            if j - i < 1 or j - i > 6 or j >= s.length() or s[j] != ';' {
                return (nil, 0, 0, false)
            }
            let (r64, _) = strconv::parse_int(s[i..<j], 16, 0)
            r = r64 as integer
            end = j + 1
        } else {
            let mutable j = i
            while j < s.length() and is_digit(s[j]) {
                j += 1
            }
            if j - i < 1 or j - i > 7 or j >= s.length() or s[j] != ';' {
                return (nil, 0, 0, false)
            }
            (r, _) = strconv::atoi(s[i..<j])
            end = j + 1
        }
        if r > unicode::MAX_RUNE or r == 0 {
            r = unicode::REPLACEMENT_CHAR
        }
        return (&Plain { text: r as character as string }, start, end, true)
    }
    {
        let mutable j = i + 1
        while j < s.length() and j - i < 64 {
            if s[j] == '&' {
                break
            }
            if s[j] == ';' {
                {
                    let (r, ok) = html_entity[s[i..<j + 1]]
                    if ok {
                        return (&Plain { text: r }, start, j + 1, true)
                    }
                }
                break
            }
            j += 1
        }
    }
    return (nil, 0, 0, false)
}

export struct HTMLTag {
    export text: string,
}

export function (&HTMLTag).inline() {
}

export function (x: &HTMLTag).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string(x.text)
}

function (mutable x: &HTMLTag).print_markdown(buf: &bytes::Buffer) {
    x.print_html(buf)
}

export function (x: &HTMLTag).print_text(buf: &bytes::Buffer) {
}

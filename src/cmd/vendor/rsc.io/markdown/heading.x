// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/heading.go
module markdown

import bytes
import fmt
import strings

export struct Heading {
    export position: Position,
    export level: integer,
    export text: &Text,
    export id: string,
}

export function (self_recv: Heading).pos() -> Position {
    return self_recv.position.pos()
}

export function (mutable b: &Heading).print_html(mutable buf: &bytes::Buffer) {
    fmt::fprintf(buf, "<h%d", b.level)
    if b.id != "" {
        fmt::fprintf(buf, " id=\"%s\"", html_quote_escaper.replace(b.id))
    }
    buf.write_byte('>')
    b.text.print_html(buf)
    fmt::fprintf(buf, "</h%d>\n", b.level)
}

function (mutable b: &Heading).print_markdown(mutable buf: &bytes::Buffer, mutable s: MdState) {
    buf.write_string(s.prefix)
    {
        let mutable i = 0
        while i < b.level {
            buf.write_byte('#')
            i += 1
        }
    }
    buf.write_byte(' ')
    s.prefix = ""
    b.text.print_markdown(buf, s)
    if b.id != "" {
        buf.truncate(buf.len() - 1)
        fmt::fprintf(buf, " {#%s}\n", b.id)
    }
}

function new_atx_heading(mutable p: &ParseState, s: Line) -> (Line, boolean) {
    let mutable peek = s
    let mutable n: integer = 0
    if peek.trim_heading(&n) {
        let mutable s = peek.string()
        s = trim_right_space_tab(s)
        {
            let t = strings::trim_right(s, "#")
            if t != trim_right_space_tab(t) or t == "" {
                s = t
            }
        }
        let mutable id: string = ""
        if p.parser.heading_i_ds {
            (id, s) = extract_id(p, s)
            for c in id {
                if c >= 0x80 or not is_letter_digit(c as byte) {
                    p.corner = true
                }
            }
        }
        let pos = Position { start_line: p.lineno, end_line: p.lineno }
        p.done_block(&Heading { position: pos, level: n, text: p.new_text(pos, s), id: id })
        return (Line {}, true)
    }
    return (s, false)
}

// extract_id removes an ID attribute from s if one is present.
// It returns the attribute value and the resulting string.
// The attribute has the form "{#...}", where the "..." can contain
// any character other than '}'.
// The attribute must be followed only by whitespace.
function extract_id(mutable p: &ParseState, s: string) -> (string, string) {
    let mutable id: string = ""
    let i = strings::last_index_byte(s, '{')
    if i < 0 {
        return ("", s)
    }
    if i + 1 >= s.length() or s[i + 1] != '#' {
        p.corner = true
        return ("", s)
    }
    let j = i + strings::index_byte(s[i..], '}')
    if j < 0 or trim_right_space_tab(s[j + 1..]) != "" {
        return ("", s)
    }
    id = strings::trim_space(s[i + 2..<j])
    if id == "" {
        p.corner = true
        return ("", s)
    }
    return (s[i + 2..<j], s[..<i])
}

function new_setext_heading(mutable p: &ParseState, s: Line) -> (Line, boolean) {
    let mutable n: integer = 0
    let mutable peek = s
    if p.next_b() == p.para() and peek.trim_setext(&n) {
        p.close_block()
        let (para, ok) = try_as<&Paragraph>(p.last())
        if not ok {
            return (s, false)
        }
        p.delete_last()
        p.done_block(&Heading {
            position: Position { start_line: para.position.start_line, end_line: p.lineno },
            level: n,
            text: para.text,
            id: "",
        })
        return (Line {}, true)
    }
    return (s, false)
}

function (mutable s: &Line).trim_heading(mutable width: &integer) -> boolean {
    let mutable t = *s
    t.trim_space(0, 3, false)
    if not t.trim('#') {
        return false
    }
    let mutable n = 1
    while n < 6 and t.trim('#') {
        n += 1
    }
    if not t.trim_space(1, 1, true) {
        return false
    }
    *width = n
    *s = t
    return true
}

function (s: &Line).trim_setext(mutable n: &integer) -> boolean {
    let mutable t = *s
    t.trim_space(0, 3, false)
    let c = t.peek()
    if c == '-' or c == '=' {
        while t.trim(c) {
        }
        t.skip_space()
        if t.eof() {
            if c == '=' {
                *n = 1
            } else {
                *n = 2
            }
            return true
        }
    }
    return false
}

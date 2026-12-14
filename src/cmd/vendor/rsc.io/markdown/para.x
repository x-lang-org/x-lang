// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/para.go
module markdown

import bytes
import strings

export struct Empty {
    export position: Position,
}

export function (self_recv: Empty).pos() -> Position {
    return self_recv.position.pos()
}

export function (b: &Empty).print_html(buf: &bytes::Buffer) {
}

function (b: &Empty).print_markdown(_: &bytes::Buffer, _: MdState) {
}

export struct Paragraph {
    export position: Position,
    export text: &Text,
}

export function (self_recv: Paragraph).pos() -> Position {
    return self_recv.position.pos()
}

export function (mutable b: &Paragraph).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<p>")
    b.text.print_html(buf)
    buf.write_string("</p>\n")
}

function (mutable b: &Paragraph).print_markdown(buf: &bytes::Buffer, s: MdState) {
    b.text.print_markdown(buf, s)
}

struct ParaBuilder {
    text: [string],
    table: &TableBuilder,
}

function (b: &ParaBuilder).extend(p: &ParseState, s: Line) -> (Line, boolean) {
    return (s, false)
}

function (mutable b: &ParaBuilder).build(p: BuildState) -> Block {
    if b.table != nil {
        return b.table.build(p)
    }
    let mutable s = strings::join(b.text, "\n")
    while s != "" {
        let (end, ok) = parse_link_ref_def(p, s)
        if not ok {
            break
        }
        s = s[skip_space(s, end)..]
    }
    if s == "" {
        return &Empty { position: p.pos() }
    }
    let mutable pos = p.pos()
    pos.end_line = pos.start_line + b.text.length() - 1
    return &Paragraph { position: pos, text: p.new_text(pos, s) }
}

function new_para(mutable p: &ParseState, mutable s: Line) -> (Line, boolean) {
    let mutable b = p.para()
    let indented = p.line_depth == p.stack.length() - 2
    let text = s.trim_space_string()
    if b != nil and b.table != nil {
        if indented and text != "" and text != "|" {
            b.table.add_row(text)
            return (Line {}, true)
        }
        b = nil
    }
    if p.parser.table and b != nil and indented and b.text.length() > 0 and is_table_start(b.text[b.text.length() - 1], text) {
        let hdr = b.text[b.text.length() - 1]
        b.text = b.text[..<b.text.length() - 1]
        let mutable tb = &ParaBuilder {}
        p.add_block(tb)
        tb.table = &TableBuilder {}
        tb.table.start(hdr, text)
        return (Line {}, true)
    }
    if b != nil {
        {
            let mutable i = p.line_depth
            while i < p.stack.length() {
                p.stack[i].pos.end_line = p.lineno
                i += 1
            }
        }
    } else {
        b = &ParaBuilder {}
        p.add_block(b)
    }
    b.text = b.text.appending(text)
    return (Line {}, true)
}

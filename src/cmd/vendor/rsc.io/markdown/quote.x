// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/quote.go
module markdown

import bytes

export struct Quote {
    export position: Position,
    export blocks: [Block],
}

export function (self_recv: Quote).pos() -> Position {
    return self_recv.position.pos()
}

export function (b: &Quote).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<blockquote>\n")
    for c in b.blocks {
        c.print_html(buf)
    }
    buf.write_string("</blockquote>\n")
}

function (b: &Quote).print_markdown(buf: &bytes::Buffer, mutable s: MdState) {
    s.prefix += "> "
    print_markdown_blocks(b.blocks, buf, s)
}

function trim_quote(s: Line) -> (Line, boolean) {
    let mutable t = s
    t.trim_space(0, 3, false)
    if not t.trim('>') {
        return (s, false)
    }
    t.trim_space(0, 1, true)
    return (t, true)
}

struct QuoteBuilder {}

function new_quote(mutable p: &ParseState, s: Line) -> (Line, boolean) {
    {
        let (line, ok) = trim_quote(s)
        if ok {
            p.add_block(&QuoteBuilder {})
            return (line, true)
        }
    }
    return (s, false)
}

function (b: &QuoteBuilder).extend(p: &ParseState, s: Line) -> (Line, boolean) {
    return trim_quote(s)
}

function (b: &QuoteBuilder).build(p: BuildState) -> Block {
    return &Quote { position: p.pos(), blocks: p.blocks() }
}

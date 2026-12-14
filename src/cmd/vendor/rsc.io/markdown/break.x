// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/break.go
module markdown

import bytes

export struct ThematicBreak {
    export position: Position,
    raw: string,
}

export function (self_recv: ThematicBreak).pos() -> Position {
    return self_recv.position.pos()
}

export function (b: &ThematicBreak).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<hr />\n")
}

function (b: &ThematicBreak).print_markdown(mutable buf: &bytes::Buffer, s: MdState) {
    buf.write_string(s.prefix)
    buf.write_string(b.raw)
    buf.write_byte('\n')
}

function new_hr(mutable p: &ParseState, mutable s: Line) -> (Line, boolean) {
    if is_hr(s) {
        p.done_block(&ThematicBreak { position: Position { start_line: p.lineno, end_line: p.lineno }, raw: s.string() })
        return (Line {}, true)
    }
    return (s, false)
}

function is_hr(s: Line) -> boolean {
    let mutable t = s
    t.trim_space(0, 3, false)
    {
        let c = t.peek()
        when c is {
            '-' | '_' | '*' => {
                {
                    let mutable i = 0
                    loop {
                        if not t.trim(c) {
                            if i >= 3 {
                                break
                            }
                            return false
                        }
                        t.skip_space()
                        i += 1
                    }
                }
                return t.eof()
            }
        }
    }
    return false
}

export struct HardBreak {}

export function (&HardBreak).inline() {
}

export function (x: &HardBreak).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<br />\n")
}

function (x: &HardBreak).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_string("\\\n")
}

export function (x: &HardBreak).print_text(mutable buf: &bytes::Buffer) {
    buf.write_string("\n")
}

export struct SoftBreak {}

export function (&SoftBreak).inline() {
}

export function (x: &SoftBreak).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("\n")
}

function (x: &SoftBreak).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_string("\n")
}

export function (x: &SoftBreak).print_text(mutable buf: &bytes::Buffer) {
    buf.write_string("\n")
}

function parse_break(_: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    let mutable start = i
    while start > 0 and (s[start - 1] == ' ' or s[start - 1] == '\t') {
        start -= 1
    }
    let mutable end = i + 1
    while end < s.length() and (s[end] == ' ' or s[end] == '\t') {
        end += 1
    }
    if i >= 2 and s[i - 1] == ' ' and s[i - 2] == ' ' {
        return (&HardBreak {}, start, end, true)
    }
    return (&SoftBreak {}, start, end, true)
}

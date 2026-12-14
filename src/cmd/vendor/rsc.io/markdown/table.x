// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/table.go
module markdown

import bytes
import strings

type TableTrimmed = string

function is_table_space(c: byte) -> boolean {
    return c == ' ' or c == '\t' or c == '\v' or c == '\f'
}

function table_trim_space(s: string) -> string {
    let mutable i = 0
    while i < s.length() and is_table_space(s[i]) {
        i += 1
    }
    let mutable j = s.length()
    while j > i and is_table_space(s[j - 1]) {
        j -= 1
    }
    return s[i..<j]
}

function table_trim_outer(mutable row: string) -> TableTrimmed {
    row = table_trim_space(row)
    if row.length() > 0 and row[0] == '|' {
        row = row[1..]
    }
    if row.length() > 0 and row[row.length() - 1] == '|' {
        row = row[..<row.length() - 1]
    }
    return row as TableTrimmed
}

function is_table_start(hdr1: string, delim1: string) -> boolean {
    let mutable col = 0
    let delim = table_trim_outer(delim1)
    let mutable i = 0
    loop {
        while i < delim.length() and is_table_space(delim[i]) {
            i += 1
        }
        if i >= delim.length() {
            break
        }
        if i < delim.length() and delim[i] == ':' {
            i += 1
        }
        if i >= delim.length() or delim[i] != '-' {
            return false
        }
        i += 1
        while i < delim.length() and delim[i] == '-' {
            i += 1
        }
        if i < delim.length() and delim[i] == ':' {
            i += 1
        }
        while i < delim.length() and is_table_space(delim[i]) {
            i += 1
        }
        if i < delim.length() and delim[i] == '|' {
            i += 1
        }
        col += 1
    }
    if strings::trim_space(hdr1) == "|" {
        return false
    }
    return col == table_count(table_trim_outer(hdr1))
}

function table_count(row: TableTrimmed) -> integer {
    let mutable col = 1
    let mutable prev = 0 as byte
    {
        let mutable i = 0
        while i < row.length() {
            let c = row[i]
            if c == '|' and prev != '\\' {
                col += 1
            }
            prev = c
            i += 1
        }
    }
    return col
}

struct TableBuilder {
    hdr: TableTrimmed,
    delim: TableTrimmed,
    rows: [TableTrimmed],
}

function (mutable b: &TableBuilder).start(hdr: string, delim: string) {
    b.hdr = table_trim_outer(hdr)
    b.delim = table_trim_outer(delim)
}

function (mutable b: &TableBuilder).add_row(row: string) {
    b.rows = b.rows.appending(table_trim_outer(row))
}

export struct Table {
    export position: Position,
    export header: [&Text],
    export align: [string],
    export rows: [[&Text]],
}

export function (self_recv: Table).pos() -> Position {
    return self_recv.position.pos()
}

export function (t: &Table).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<table>\n")
    buf.write_string("<thead>\n")
    buf.write_string("<tr>\n")
    for (i, hdr) in t.header {
        buf.write_string("<th")
        if t.align[i] != "" {
            buf.write_string(" align=\"")
            buf.write_string(t.align[i])
            buf.write_string("\"")
        }
        buf.write_string(">")
        hdr.print_html(buf)
        buf.write_string("</th>\n")
    }
    buf.write_string("</tr>\n")
    buf.write_string("</thead>\n")
    if t.rows.length() > 0 {
        buf.write_string("<tbody>\n")
        for row in t.rows {
            buf.write_string("<tr>\n")
            for (i, cell) in row {
                buf.write_string("<td")
                if i < t.align.length() and t.align[i] != "" {
                    buf.write_string(" align=\"")
                    buf.write_string(t.align[i])
                    buf.write_string("\"")
                }
                buf.write_string(">")
                cell.print_html(buf)
                buf.write_string("</td>\n")
            }
            buf.write_string("</tr>\n")
        }
        buf.write_string("</tbody>\n")
    }
    buf.write_string("</table>\n")
}

function (t: &Table).print_markdown(buf: &bytes::Buffer, s: MdState) {
}

function (mutable b: &TableBuilder).build(p: BuildState) -> Block {
    let mutable pos = p.pos()
    pos.start_line -= 1
    pos.end_line = pos.start_line + 1 + b.rows.length()
    let mutable t = &Table { position: pos }
    let width = table_count(b.hdr)
    t.header = b.parse_row(p, b.hdr, pos.start_line, width)
    t.align = b.parse_align(b.delim, width)
    t.rows = ([[&Text]])::with_length(b.rows.length())
    for (i, row) in b.rows {
        t.rows[i] = b.parse_row(p, row, pos.start_line + 2 + i, width)
    }
    return t
}

function (b: &TableBuilder).parse_row(p: BuildState, row: TableTrimmed, line: integer, width: integer) -> [&Text] {
    let mutable out = ([&Text])::with_capacity(width)
    let pos = Position { start_line: line, end_line: line }
    let mutable start = 0
    let mutable unesc = nop
    {
        let mutable i = 0
        while i < row.length() {
            let c = row[i]
            if c == '\\' and i + 1 < row.length() and row[i + 1] == '|' {
                unesc = table_unescape
                i += 1
                i += 1
                continue
            }
            if c == '|' {
                out = out.appending(p.new_text(pos, unesc(strings::trim(row[start..<i] as string, " \t\v\f"))))
                if out.length() == width {
                    return out
                }
                start = i + 1
                unesc = nop
            }
            i += 1
        }
    }
    out = out.appending(p.new_text(pos, unesc(strings::trim(row[start..] as string, " \t\v\f"))))
    while out.length() < width {
        out = out.appending(p.new_text(pos, ""))
    }
    return out
}

function nop(text: string) -> string {
    return text
}

function table_unescape(text: string) -> string {
    let mutable out = ([byte])::with_capacity(text.length())
    {
        let mutable i = 0
        while i < text.length() {
            let mutable c = text[i]
            if c == '\\' and i + 1 < text.length() and text[i + 1] == '|' {
                i += 1
                c = '|'
            }
            out = out.appending(c)
            i += 1
        }
    }
    return out as string
}

function (b: &TableBuilder).parse_align(delim: TableTrimmed, n: integer) -> [string] {
    let mutable align = ([string])::with_capacity(table_count(delim))
    let mutable start = 0
    {
        let mutable i = 0
        while i < delim.length() {
            if delim[i] == '|' {
                align = align.appending(table_align(delim[start..<i] as string))
                start = i + 1
            }
            i += 1
        }
    }
    align = align.appending(table_align(delim[start..] as string))
    return align
}

function table_align(mutable cell: string) -> string {
    cell = table_trim_space(cell)
    let l = cell[0] == ':'
    let r = cell[cell.length() - 1] == ':'
    when {
        l and r => {
            return "center"
        }
        l => {
            return "left"
        }
        r => {
            return "right"
        }
    }
    return ""
}

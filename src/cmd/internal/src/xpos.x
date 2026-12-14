// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements the compressed encoding of source
// positions using a lookup table.

// Translated from go1.27.5 src/cmd/internal/src/xpos.go
module src

import fmt

// XPos is a more compact representation of Pos.
export struct XPos {
    index: int32,
    lico: Lico,
}

export function (self_recv: XPos).col() -> uint {
    return self_recv.lico.col()
}

export function (self_recv: XPos).is_stmt() -> uint {
    return self_recv.lico.is_stmt()
}

export function (self_recv: XPos).line() -> uint {
    return self_recv.lico.line()
}

export function (self_recv: XPos).same_line(y: Lico) -> boolean {
    return self_recv.lico.same_line(y)
}

export function (self_recv: XPos).xlogue() -> PosXlogue {
    return self_recv.lico.xlogue()
}

function (self_recv: XPos).with_stmt(stmt: uint) -> Lico {
    return self_recv.lico.with_stmt(stmt)
}

// no_x_pos is a valid unknown position.
export let mutable no_x_pos = XPos {}

// XPos.is_known reports whether the position p is known.
// XPos.IsKnown() matches Pos.IsKnown() for corresponding
// positions.
export function (p: XPos).is_known() -> boolean {
    return p.index != 0 or p.lico.line() != 0
}

// XPos.before reports whether the position p comes before q in the source.
// For positions with different bases, ordering is by base index.
export function (p: XPos).before(q: XPos) -> boolean {
    let n = p.index
    let m = q.index
    return n < m or (n == m and p.lico < q.lico)
}

// XPos.same_file reports whether p and q are positions in the same file.
export function (p: XPos).same_file(q: XPos) -> boolean {
    return p.index == q.index
}

// XPos.same_file_and_line reports whether p and q are positions on the same line in the same file.
export function (p: XPos).same_file_and_line(q: XPos) -> boolean {
    return p.index == q.index and p.lico.same_line(q.lico)
}

// XPos.after reports whether the position p comes after q in the source.
// For positions with different bases, ordering is by base index.
export function (p: XPos).after(q: XPos) -> boolean {
    let n = p.index
    let m = q.index
    return n > m or (n == m and p.lico > q.lico)
}

// XPos.with_not_stmt returns the same location to be marked with DWARF is_stmt=0
export function (mutable p: XPos).with_not_stmt() -> XPos {
    p.lico = p.lico.with_not_stmt()
    return p
}

// XPos.with_default_stmt returns the same location with undetermined is_stmt
export function (mutable p: XPos).with_default_stmt() -> XPos {
    p.lico = p.lico.with_default_stmt()
    return p
}

// XPos.with_is_stmt returns the same location to be marked with DWARF is_stmt=1
export function (mutable p: XPos).with_is_stmt() -> XPos {
    p.lico = p.lico.with_is_stmt()
    return p
}

// XPos.with_bogus_line returns a bogus line that won't match any recorded for the source code.
// Its use is to disrupt the statements within an infinite loop so that the debugger
// will not itself loop infinitely waiting for the line number to change.
// gdb chooses not to display the bogus line; delve shows it with a complaint, but the
// alternative behavior is to hang.
export function (mutable p: XPos).with_bogus_line() -> XPos {
    if p.index == 0 {
        panic("Assigning a bogus line to XPos with no file will cause mysterious downstream failures.")
    }
    p.lico = make_bogus_lico()
    return p
}

// XPos.with_xlogue returns the same location but marked with DWARF function prologue/epilogue
export function (mutable p: XPos).with_xlogue(x: PosXlogue) -> XPos {
    p.lico = p.lico.with_xlogue(x)
    return p
}

// XPos.line_number returns a string for the line number, "?" if it is not known.
export function (p: XPos).line_number() -> string {
    if not p.is_known() {
        return "?"
    }
    return p.lico.line_number()
}

// XPos.column_number returns a string for the column number, "?" if it is not known.
export function (p: XPos).column_number() -> string {
    if not p.is_known() {
        return "?"
    }
    return fmt::sprintf("%d", p.lico.col())
}

// XPos.file_index returns a smallish non-negative integer corresponding to the
// file for this source position.  Smallish is relative; it can be thousands
// large, but not millions.
export function (p: XPos).file_index() -> int32 {
    return p.index
}

export function (p: XPos).line_number_html() -> string {
    if not p.is_known() {
        return "?"
    }
    return p.lico.line_number_html()
}

// XPos.at_column1 returns the same location but shifted to column 1.
export function (mutable p: XPos).at_column1() -> XPos {
    p.lico = p.lico.at_column1()
    return p
}

// A PosTable tracks Pos -> XPos conversions and vice versa.
// Its zero value is a ready-to-use PosTable.
export struct PosTable {
    base_list: [&PosBase],
    index_map: {&PosBase: integer},
    name_map: {string: integer},
}

// PosTable.x_pos returns the corresponding XPos for the given pos,
// adding pos to t if necessary.
export function (mutable t: &PosTable).x_pos(pos: Pos) -> XPos {
    return XPos { index: t.base_index(pos.base_field), lico: pos.lico }
}

function (mutable t: &PosTable).base_index(mutable base: &PosBase) -> int32 {
    if base == nil {
        return 0
    }
    {
        let (i, ok) = t.index_map[base]
        if ok {
            return i as int32
        }
    }
    if base.file_index_field >= 0 {
        panic("PosBase already registered with a PosTable")
    }
    if t.index_map == nil {
        t.base_list = t.base_list.appending(nil)
        t.index_map = ({&PosBase: integer})::new()
        t.name_map = ({string: integer})::new()
    }
    let i = t.base_list.length()
    t.index_map[base] = i
    t.base_list = t.base_list.appending(base)
    let (mutable file_index, ok) = t.name_map[base.abs_filename_field]
    if not ok {
        file_index = t.name_map.length()
        t.name_map[base.abs_filename_field] = file_index
    }
    base.file_index_field = file_index
    return i as int32
}

// PosTable.pos returns the corresponding Pos for the given p.
// If p cannot be translated via t, the function panics.
export function (t: &PosTable).pos(p: XPos) -> Pos {
    let mutable base: &PosBase = nil
    if p.index != 0 {
        base = t.base_list[p.index]
    }
    return Pos { base_field: base, lico: p.lico }
}

// PosTable.file_table returns a slice of all files used to build this package.
export function (t: &PosTable).file_table() -> [string] {
    let mutable file_lut = ([string])::with_length(t.name_map.length())
    for (str, i) in t.name_map {
        file_lut[i] = str
    }
    return file_lut
}

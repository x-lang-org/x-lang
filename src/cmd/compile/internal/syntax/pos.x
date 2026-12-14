// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/pos.go
module syntax

import fmt

// POS_MAX is the largest line or column value that can be represented without loss.
// Incoming values (arguments) larger than PosMax will be set to PosMax.
// Keep this consistent with maxLineCol in go/scanner.
export const POS_MAX = 1 << 30

// A Pos represents an absolute (line, col) source position
// with a reference to position base for computing relative
// (to a file, or line directive) position information.
// Pos values are intentionally light-weight so that they
// can be created without too much concern about space use.
export struct Pos {
    base_field: &PosBase,
    line_field: uint32,
    col_field: uint32,
}

// make_pos returns a new Pos for the given PosBase, line and column.
export function make_pos(base: &PosBase, line: uint, col: uint) -> Pos {
    return Pos { base_field: base, line_field: sat32(line), col_field: sat32(col) }
}

export function (pos: Pos).pos() -> Pos {
    return pos
}

export function (pos: Pos).is_known() -> boolean {
    return pos.line_field > 0
}

export function (pos: Pos).base() -> &PosBase {
    return pos.base_field
}

export function (pos: Pos).line() -> uint {
    return pos.line_field as uint
}

export function (pos: Pos).col() -> uint {
    return pos.col_field as uint
}

// Pos.file_base returns the PosBase of the file containing pos,
// skipping over intermediate PosBases from //line directives.
// The result is nil if pos doesn't have a file base.
export function (pos: Pos).file_base() -> &PosBase {
    let mutable b = pos.base_field
    while b != nil and b != b.pos_field.base_field {
        b = b.pos_field.base_field
    }
    return b
}

export function (mutable pos: Pos).rel_filename() -> string {
    return pos.base_field.filename()
}

export function (pos: Pos).rel_line() -> uint {
    let mutable b = pos.base_field
    if b.line() == 0 {
        return 0
    }
    return b.line() + pos.line() - b.pos().line()
}

export function (pos: Pos).rel_col() -> uint {
    let mutable b = pos.base_field
    if b.col() == 0 {
        return 0
    }
    if pos.line() == b.pos().line() {
        return b.col() + pos.col() - b.pos().col()
    }
    return pos.col()
}

// Pos.cmp compares the positions p and q and returns a result r as follows:
// r <  0: p is before q
// r == 0: p and q are the same position (but may not be identical)
// r >  0: p is after q
// If p and q are in different files, p is before q if the filename
// of p sorts lexicographically before the filename of q.
export function (p: Pos).cmp(q: Pos) -> integer {
    let pname = p.rel_filename()
    let qname = q.rel_filename()
    when {
        pname < qname => {
            return -1
        }
        pname > qname => {
            return +1
        }
    }
    let pline = p.line()
    let qline = q.line()
    when {
        pline < qline => {
            return -1
        }
        pline > qline => {
            return +1
        }
    }
    let pcol = p.col()
    let qcol = q.col()
    when {
        pcol < qcol => {
            return -1
        }
        pcol > qcol => {
            return +1
        }
    }
    return 0
}

export function (pos: Pos).string() -> string {
    let rel = Position_ { filename: pos.rel_filename(), line: pos.rel_line(), col: pos.rel_col() }
    let abs = Position_ { filename: pos.base().pos().rel_filename(), line: pos.line(), col: pos.col() }
    let mutable s = rel.string()
    if rel != abs {
        s += "[" + abs.string() + "]"
    }
    return s
}

// TODO(gri) cleanup: find better name, avoid conflict with position in error_test.go
struct Position_ {
    filename: string,
    line: uint,
    col: uint,
}

export function (p: Position_).string() -> string {
    if p.line == 0 {
        if p.filename == "" {
            return "<unknown position>"
        }
        return p.filename
    }
    if p.col == 0 {
        return fmt::sprintf("%s:%d", p.filename, p.line)
    }
    return fmt::sprintf("%s:%d:%d", p.filename, p.line, p.col)
}

// A PosBase represents the base for relative position information:
// At position pos, the relative position is filename:line:col.
export struct PosBase {
    pos_field: Pos,
    filename_field: string,
    line_field: uint32,
    col_field: uint32,
    trimmed_field: boolean,
}

// new_file_base returns a new PosBase for the given filename.
// A file PosBase's position is relative to itself, with the
// position being filename:1:1.
export function new_file_base(filename: string) -> &PosBase {
    return new_trimmed_file_base(filename, false)
}

// new_trimmed_file_base is like NewFileBase, but allows specifying Trimmed.
export function new_trimmed_file_base(filename: string, trimmed: boolean) -> &PosBase {
    let mutable base = &PosBase {
        pos_field: make_pos(nil, LINEBASE, COLBASE),
        filename_field: filename,
        line_field: LINEBASE,
        col_field: COLBASE,
        trimmed_field: trimmed,
    }
    base.pos_field.base_field = base
    return base
}

// new_line_base returns a new PosBase for a line directive "line filename:line:col"
// relative to pos, which is the position of the character immediately following
// the comment containing the line directive. For a directive in a line comment,
// that position is the beginning of the next line (i.e., the newline character
// belongs to the line comment).
export function new_line_base(pos: Pos, filename: string, trimmed: boolean, line: uint, col: uint) -> &PosBase {
    return &PosBase {
        pos_field: pos,
        filename_field: filename,
        line_field: sat32(line),
        col_field: sat32(col),
        trimmed_field: trimmed,
    }
}

export function (base: &PosBase).is_file_base() -> boolean {
    if base == nil {
        return false
    }
    return base.pos_field.base_field == base
}

export function (base: &PosBase).pos() -> Pos {
    if base == nil {
        return Pos {}
    }
    return base.pos_field
}

export function (base: &PosBase).filename() -> string {
    if base == nil {
        return ""
    }
    return base.filename_field
}

export function (base: &PosBase).line() -> uint {
    if base == nil {
        return 0
    }
    return base.line_field as uint
}

export function (base: &PosBase).col() -> uint {
    if base == nil {
        return 0
    }
    return base.col_field as uint
}

export function (base: &PosBase).trimmed() -> boolean {
    if base == nil {
        return false
    }
    return base.trimmed_field
}

function sat32(x: uint) -> uint32 {
    if x > POS_MAX {
        return POS_MAX
    }
    return x as uint32
}

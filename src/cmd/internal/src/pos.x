// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements the encoding of source positions.

// Translated from go1.27.5 src/cmd/internal/src/pos.go
module src

import bytes
import fmt
import io

// A Pos encodes a source position consisting of a (line, column) number pair
// and a position base. A zero Pos is a ready to use "unknown" position (nil
// position base and zero line number).
// The (line, column) values refer to a position in a file independent of any
// position base ("absolute" file position).
// The position base is used to determine the "relative" position, that is the
// filename and line number relative to the position base. If the base refers
// to the current file, there is no difference between absolute and relative
// positions. If it refers to a //line directive, a relative position is relative
// to that directive. A position base in turn contains the position at which it
// was introduced in the current file.
export struct Pos {
    base_field: &PosBase,
    lico: Lico,
}

export function (self_recv: Pos).col() -> uint {
    return self_recv.lico.col()
}

export function (self_recv: Pos).is_stmt() -> uint {
    return self_recv.lico.is_stmt()
}

export function (self_recv: Pos).line() -> uint {
    return self_recv.lico.line()
}

export function (self_recv: Pos).same_line(y: Lico) -> boolean {
    return self_recv.lico.same_line(y)
}

export function (self_recv: Pos).xlogue() -> PosXlogue {
    return self_recv.lico.xlogue()
}

function (self_recv: Pos).at_column1() -> Lico {
    return self_recv.lico.at_column1()
}

function (self_recv: Pos).with_default_stmt() -> Lico {
    return self_recv.lico.with_default_stmt()
}

function (self_recv: Pos).with_is_stmt() -> Lico {
    return self_recv.lico.with_is_stmt()
}

function (self_recv: Pos).with_not_stmt() -> Lico {
    return self_recv.lico.with_not_stmt()
}

function (self_recv: Pos).with_stmt(stmt: uint) -> Lico {
    return self_recv.lico.with_stmt(stmt)
}

function (self_recv: Pos).with_xlogue(xlogue: PosXlogue) -> Lico {
    return self_recv.lico.with_xlogue(xlogue)
}

// no_pos is a valid unknown position.
export let mutable no_pos = Pos {}

// make_pos creates a new Pos value with the given base, and (file-absolute)
//line and column.
export function make_pos(base: &PosBase, line: uint, col: uint) -> Pos {
    return Pos { base_field: base, lico: make_lico(line, col) }
}

// Pos.is_known reports whether the position p is known.
// A position is known if it either has a non-nil
// position base, or a non-zero line number.
export function (p: Pos).is_known() -> boolean {
    return p.base_field != nil or p.lico.line() != 0
}

// Pos.before reports whether the position p comes before q in the source.
// For positions in different files, ordering is by filename.
export function (p: Pos).before(q: Pos) -> boolean {
    let n = p.filename()
    let m = q.filename()
    return n < m or (n == m and p.lico < q.lico)
}

// Pos.after reports whether the position p comes after q in the source.
// For positions in different files, ordering is by filename.
export function (p: Pos).after(q: Pos) -> boolean {
    let n = p.filename()
    let m = q.filename()
    return n > m or (n == m and p.lico > q.lico)
}

export function (p: Pos).line_number() -> string {
    if not p.is_known() {
        return "?"
    }
    return p.lico.line_number()
}

export function (p: Pos).line_number_html() -> string {
    if not p.is_known() {
        return "?"
    }
    return p.lico.line_number_html()
}

// Pos.filename returns the name of the actual file containing this position.
export function (mutable p: Pos).filename() -> string {
    return p.base_field.pos().rel_filename()
}

// Pos.base returns the position base.
export function (p: Pos).base() -> &PosBase {
    return p.base_field
}

// Pos.set_base sets the position base.
export function (mutable p: &Pos).set_base(base: &PosBase) {
    p.base_field = base
}

// Pos.rel_filename returns the filename recorded with the position's base.
export function (mutable p: Pos).rel_filename() -> string {
    return p.base_field.filename()
}

// Pos.rel_line returns the line number relative to the position's base.
export function (p: Pos).rel_line() -> uint {
    let mutable b = p.base_field
    if b.line() == 0 {
        return 0
    }
    return b.line() + p.lico.line() - b.pos().lico.line()
}

// Pos.rel_col returns the column number relative to the position's base.
export function (p: Pos).rel_col() -> uint {
    let mutable b = p.base_field
    if b.col() == 0 {
        return 0
    }
    if p.lico.line() == b.pos().lico.line() {
        return b.col() + p.lico.col() - b.pos().lico.col()
    }
    return p.lico.col()
}

// AbsFilename() returns the absolute filename recorded with the position's base.
export function (mutable p: Pos).abs_filename() -> string {
    return p.base_field.abs_filename()
}

// Pos.file_index returns the file index of the position's base's absolute
// filename within the PosTable that it was registered.
export function (mutable p: Pos).file_index() -> integer {
    return p.base_field.file_index()
}

export function (p: Pos).string() -> string {
    return p.format(true, true)
}

// Pos.format formats a position as "filename:line" or "filename:line:column",
// controlled by the showCol flag and if the column is known (!= 0).
// For positions relative to line directives, the original position is
// shown as well, as in "filename:line[origfile:origline:origcolumn]" if
// showOrig is set.
export function (p: Pos).format(show_col: boolean, show_orig: boolean) -> string {
    let mutable buf = &bytes::Buffer {}
    p.write_to(buf, show_col, show_orig)
    return buf.string()
}

// Pos.write_to a position to w, formatted as Format does.
export function (p: Pos).write_to(w: io::Writer, show_col: boolean, show_orig: boolean) {
    if not p.is_known() {
        io::write_string(w, "<unknown line number>")
        return
    }
    {
        let mutable b = p.base_field
        if b == b.pos().base_field {
            format(w, p.filename(), p.lico.line(), p.lico.col(), show_col)
            return
        }
    }
    format(w, p.rel_filename(), p.rel_line(), p.rel_col(), show_col)
    if show_orig {
        io::write_string(w, "[")
        format(w, p.filename(), p.lico.line(), p.lico.col(), show_col)
        io::write_string(w, "]")
    }
}

// format formats a (filename, line, col) tuple as "filename:line" (showCol
// is false or col == 0) or "filename:line:column" (showCol is true and col != 0).
function format(w: io::Writer, filename: string, line: uint, col: uint, show_col: boolean) {
    io::write_string(w, filename)
    io::write_string(w, ":")
    fmt::fprint(w, line)
    if show_col and 0 < col and col < COL_MAX {
        io::write_string(w, ":")
        fmt::fprint(w, col)
    }
}

// formatstr wraps format to return a string.
function formatstr(filename: string, line: uint, col: uint, show_col: boolean) -> string {
    let mutable buf = &bytes::Buffer {}
    format(buf, filename, line, col, show_col)
    return buf.string()
}

// A PosBase encodes a filename and base position.
// Typically, each file and line directive introduce a PosBase.
export struct PosBase {
    pos_field: Pos,
    filename_field: string,
    abs_filename_field: string,
    line_field: uint,
    col_field: uint,
    inl: integer,
    file_index_field: integer,
}

// new_file_base returns a new *PosBase for a file with the given (relative and
// absolute) filenames.
export function new_file_base(filename: string, abs_filename: string) -> &PosBase {
    let mutable base = &PosBase {
        filename_field: filename,
        abs_filename_field: abs_filename,
        line_field: 1,
        col_field: 1,
        inl: -1,
        file_index_field: -1,
    }
    base.pos_field = make_pos(base, 1, 1)
    return base
}

// new_line_pragma_base returns a new *PosBase for a line directive of the form
// //line filename:line:col
// /*line filename:line:col*/
// at position pos.
export function new_line_pragma_base(pos: Pos, filename: string, abs_filename: string, line: uint, col: uint) -> &PosBase {
    return &PosBase {
        pos_field: pos,
        filename_field: filename,
        abs_filename_field: abs_filename,
        line_field: line,
        col_field: col,
        inl: -1,
        file_index_field: -1,
    }
}

// new_inlining_base returns a copy of the orig PosBase with the given inlining
// index. If orig == nil, NewInliningBase panics.
export function new_inlining_base(orig: &PosBase, inl_tree_index: integer) -> &PosBase {
    if orig == nil {
        panic("no old PosBase")
    }
    let mutable base = *orig
    base.inl = inl_tree_index
    base.file_index_field = -1
    if orig == orig.pos_field.base_field {
        base.pos_field.base_field = &base
    }
    return &base
}

let mutable no_pos_inner = Pos {}

// PosBase.pos returns the position at which base is located.
// If b == nil, the result is the zero position.
export function (mutable b: &PosBase).pos() -> &Pos {
    if b != nil {
        return &b.pos_field
    }
    return &no_pos_inner
}

// PosBase.filename returns the filename recorded with the base.
// If b == nil, the result is the empty string.
export function (b: &PosBase).filename() -> string {
    if b != nil {
        return b.filename_field
    }
    return ""
}

// PosBase.abs_filename returns the absolute filename recorded with the base.
// If b == nil, the result is the empty string.
export function (b: &PosBase).abs_filename() -> string {
    if b != nil {
        return b.abs_filename_field
    }
    return ""
}

// FILE_SYM_PREFIX is the linker symbol prefix that used to be used for
// linker pseudo-symbols representing file names.
export const FILE_SYM_PREFIX = "gofile.."

// PosBase.file_index returns the index of the base's absolute filename within
// its PosTable's FileTable. It panics if it hasn't been registered
// with a PosTable. If b == nil, the result is -1.
export function (b: &PosBase).file_index() -> integer {
    if b != nil {
        if b.file_index_field < 0 {
            panic("PosBase has no file index")
        }
        return b.file_index_field
    }
    return -1
}

// PosBase.line returns the line number recorded with the base.
// If b == nil, the result is 0.
export function (b: &PosBase).line() -> uint {
    if b != nil {
        return b.line_field
    }
    return 0
}

// PosBase.col returns the column number recorded with the base.
// If b == nil, the result is 0.
export function (b: &PosBase).col() -> uint {
    if b != nil {
        return b.col_field
    }
    return 0
}

// PosBase.inlining_index returns the index into the global inlining
// tree recorded with the base. If b == nil or the base has
// not been inlined, the result is < 0.
export function (b: &PosBase).inlining_index() -> integer {
    if b != nil {
        return b.inl
    }
    return -1
}

// A lico is a compact encoding of a LIne and COlumn number.
type Lico = uint32

const LINE_BITS = 20

const LINE_MAX = (1 << LINE_BITS) - 2

const BOGUS_LINE = 1

const IS_STMT_BITS = 2

const IS_STMT_MAX = (1 << IS_STMT_BITS) - 1

const XLOGUE_BITS = 2

const XLOGUE_MAX = (1 << XLOGUE_BITS) - 1

const COL_BITS = 32 - LINE_BITS - XLOGUE_BITS - IS_STMT_BITS

const COL_MAX = (1 << COL_BITS) - 1

const IS_STMT_SHIFT = 0

const IS_STMT_MASK = IS_STMT_MAX << IS_STMT_SHIFT

const XLOGUE_SHIFT = IS_STMT_BITS + IS_STMT_SHIFT

const XLOGUE_MASK = XLOGUE_MAX << XLOGUE_SHIFT

const COL_SHIFT = XLOGUE_BITS + XLOGUE_SHIFT

const LINE_SHIFT = COL_BITS + COL_SHIFT

// It is expected that the front end or a phase in SSA will usually generate positions tagged with
// PosDefaultStmt, but note statement boundaries with PosIsStmt.  Simple statements will have a single
// boundary; for loops with initialization may have one for their entry and one for their back edge
// (this depends on exactly how the loop is compiled; the intent is to provide a good experience to a
// user debugging a program; the goal is that a breakpoint set on the loop line fires both on entry
// and on iteration).  Proper treatment of non-gofmt input with multiple simple statements on a single
//line is TBD.
// Optimizing compilation will move instructions around, and some of these will become known-bad as
// step targets for debugging purposes (examples: register spills and reloads; code generated into
// the entry block; invariant code hoisted out of loops) but those instructions will still have interesting
// positions for profiling purposes. To reflect this these positions will be changed to PosNotStmt.
// When the optimizer removes an instruction marked PosIsStmt; it should attempt to find a nearby
// instruction with the same line marked PosDefaultStmt to be the new statement boundary.  I.e., the
// optimizer should make a best-effort to conserve statement boundary positions, and might be enhanced
// to note when a statement boundary is not conserved.
// Code cloning, e.g. loop unrolling or loop unswitching, is an exception to the conservation rule
// because a user running a debugger would expect to see breakpoints active in the copies of the code.
// In non-optimizing compilation there is still a role for PosNotStmt because of code generation
// into the entry block.  PosIsStmt statement positions should be conserved.
// When code generation occurs any remaining default-marked positions are replaced with not-statement
// positions.
export const POS_DEFAULT_STMT: uint = 0

export const POS_IS_STMT: uint = 1

export const POS_NOT_STMT: uint = 2

export type PosXlogue = uint

export const POS_DEFAULT_LOGUE: PosXlogue = 0

export const POS_PROLOGUE_END: PosXlogue = 1

export const POS_EPILOGUE_BEGIN: PosXlogue = 2

function make_lico_raw(line: uint, col: uint) -> Lico {
    return ((line << LINE_SHIFT) | (col << COL_SHIFT)) as Lico
}

// This is a not-position that will not be elided.
// Depending on the debugger (gdb or delve) it may or may not be displayed.
function make_bogus_lico() -> Lico {
    return make_lico_raw(BOGUS_LINE, 0).with_is_stmt()
}

function make_lico(mutable line: uint, mutable col: uint) -> Lico {
    if line >= LINE_MAX {
        line = LINE_MAX
        col = 0
    }
    if col > COL_MAX {
        col = COL_MAX
    }
    return make_lico_raw(line, col)
}

export function (x: Lico).line() -> uint {
    return (x as uint) >> LINE_SHIFT
}

export function (x: Lico).same_line(y: Lico) -> boolean {
    return 0 == (x ^ y) & ~(((1 << LINE_SHIFT) - 1) as Lico as Lico)
}

export function (x: Lico).col() -> uint {
    return ((x as uint) >> COL_SHIFT) & COL_MAX
}

export function (x: Lico).is_stmt() -> uint {
    if x == 0 {
        return POS_NOT_STMT
    }
    return ((x as uint) >> IS_STMT_SHIFT) & IS_STMT_MAX
}

export function (x: Lico).xlogue() -> PosXlogue {
    return (((x as uint) >> XLOGUE_SHIFT) & XLOGUE_MAX) as PosXlogue
}

// Lico.with_not_stmt returns a lico for the same location, but not a statement
function (x: Lico).with_not_stmt() -> Lico {
    return x.with_stmt(POS_NOT_STMT)
}

// Lico.with_default_stmt returns a lico for the same location, with default isStmt
function (x: Lico).with_default_stmt() -> Lico {
    return x.with_stmt(POS_DEFAULT_STMT)
}

// Lico.with_is_stmt returns a lico for the same location, tagged as definitely a statement
function (x: Lico).with_is_stmt() -> Lico {
    return x.with_stmt(POS_IS_STMT)
}

// Lico.with_xlogue attaches a prologue/epilogue attribute to a lico
function (mutable x: Lico).with_xlogue(xlogue: PosXlogue) -> Lico {
    if x == 0 {
        if xlogue == 0 {
            return x
        }
        x = (POS_NOT_STMT << IS_STMT_SHIFT) as Lico
    }
    return (((x as uint) & ~((XLOGUE_MAX << XLOGUE_SHIFT) as uint)) | ((xlogue as uint) << XLOGUE_SHIFT)) as Lico
}

// Lico.with_stmt returns a lico for the same location with specified is_stmt attribute
function (x: Lico).with_stmt(stmt: uint) -> Lico {
    if x == 0 {
        return 0 as Lico
    }
    return (((x as uint) & ~((IS_STMT_MAX << IS_STMT_SHIFT) as uint)) | (stmt << IS_STMT_SHIFT)) as Lico
}

function (x: Lico).line_number() -> string {
    return fmt::sprintf("%d", x.line())
}

function (x: Lico).line_number_html() -> string {
    if x.is_stmt() == POS_DEFAULT_STMT {
        return fmt::sprintf("%d", x.line())
    }
    let mutable style = "b"
    let mutable pfx = "+"
    if x.is_stmt() == POS_NOT_STMT {
        style = "s"
        pfx = ""
    }
    return fmt::sprintf("<%s>%s%d</%s>", style, pfx, x.line(), style)
}

function (x: Lico).at_column1() -> Lico {
    return make_lico(x.line(), 1).with_is_stmt()
}

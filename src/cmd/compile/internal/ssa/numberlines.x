// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/numberlines.go
module ssa

import cmd.internal.src
import fmt
import sort
import unsafe as _

//go:linkname is_poor_statement_op cmd/compile/internal/ssa.isPoorStatementOp
function is_poor_statement_op(op: Op) -> boolean {
    when op is {
        OP_ADDR | OP_LOCAL_ADDR | OP_OFF_PTR | OP_STRUCT_SELECT | OP_PHI | OP_I_TAB | OP_I_DATA | OP_I_MAKE | OP_STRING_MAKE | OP_SLICE_MAKE | OP_STRUCT_MAKE | OP_CONST_BOOL | OP_CONST8 | OP_CONST16 | OP_CONST32 | OP_CONST64 | OP_CONST32_F | OP_CONST64_F | OP_SB | OP_SP | OP_ARG_INT_REG | OP_ARG_FLOAT_REG => {
            return true
        }
    }
    return false
}

//go:linkname next_good_statement_index cmd/compile/internal/ssa.nextGoodStatementIndex
// next_good_statement_index returns an index at i or later that is believed
// to be a good place to start the statement for b.  This decision is
// based on v's Op, the possibility of a better later operation, and
// whether the values following i are the same line as v.
// If a better statement index isn't found, then i is returned.
function next_good_statement_index(v: &Value, i: integer, b: &Block) -> integer {
    if i >= b.values.length() - 1 {
        return i
    }
    if not is_poor_statement_op(v.op) {
        return i
    }
    {
        let mutable j = i + 1
        while j < b.values.length() {
            let u = b.values[j]
            if u.pos.is_stmt() == src::POS_NOT_STMT {
                j += 1
                continue
            }
            if u.pos.same_file_and_line(v.pos) {
                if is_poor_statement_op(u.op) {
                    j += 1
                    continue
                }
                return j
            }
            return i
            j += 1
        }
    }
    return i
}

//go:linkname not_stmt_boundary cmd/compile/internal/ssa.notStmtBoundary
// not_stmt_boundary reports whether a value with opcode op can never be a statement
// boundary. Such values don't correspond to a user's understanding of a
// statement boundary.
function not_stmt_boundary(op: Op) -> boolean {
    when op is {
        OP_COPY | OP_PHI | OP_VAR_DEF | OP_VAR_LIVE | OP_UNKNOWN | OP_FWD_REF | OP_ARG | OP_ARG_INT_REG | OP_ARG_FLOAT_REG => {
            return true
        }
    }
    return false
}

export function (b: &Block).first_possible_stmt_value() -> &Value {
    for v in b.values {
        if not_stmt_boundary(v.op) {
            continue
        }
        return v
    }
    return nil
}

function flc(p: src::XPos) -> string {
    if p == src::no_x_pos {
        return "none"
    }
    return fmt::sprintf("(%d):%d:%d", p.file_index(), p.line(), p.col())
}

struct FileAndPair {
    f: int32,
    lp: LineRange,
}

type FileAndPairs = [FileAndPair]

export function (fap: FileAndPairs).len() -> integer {
    return fap.length()
}

export function (fap: FileAndPairs).less(i: integer, j: integer) -> boolean {
    return fap[i].f < fap[j].f
}

export function (mutable fap: FileAndPairs).swap(i: integer, j: integer) {
    (fap[i], fap[j]) = (fap[j], fap[i])
}

//go:linkname number_lines cmd/compile/internal/ssa.numberLines
// -d=ssa/number_lines/stats=1 (that bit) for line and file distribution statistics
// -d=ssa/number_lines/debug for information about why particular values are marked as statements.
function number_lines(mutable f: &Func) {
    let po = f.postorder()
    let mutable endlines = ({ID: src::XPos})::new()
    let mutable ranges = ({integer: LineRange})::new()
    let note = function(p: src::XPos) {
        let line = p.line() as uint32
        let i = p.file_index() as integer
        let (mutable lp, found) = ranges[i]
        let mutable change = false
        if line < lp.first or not found {
            lp.first = line
            change = true
        }
        if line > lp.last {
            lp.last = line
            change = true
        }
        if change {
            ranges[i] = lp
        }
    }
    {
        let mutable j = po.length() - 1
        while j >= 0 {
            let mutable b = po[j]
            let mutable first_pos = src::no_x_pos
            let mutable first_pos_index = -1
            if b.pos.is_stmt() != src::POS_NOT_STMT {
                note(b.pos)
            }
            {
                let mutable i = 0
                while i < b.values.length() {
                    let mutable v = b.values[i]
                    if v.pos.is_stmt() != src::POS_NOT_STMT {
                        note(v.pos)
                        i = next_good_statement_index(v, i, b)
                        v = b.values[i]
                        first_pos_index = i
                        first_pos = v.pos
                        v.pos = first_pos.with_default_stmt()
                        break
                    }
                    i += 1
                }
            }
            if first_pos_index == -1 {
                let mutable line = src::no_x_pos
                for p in b.preds {
                    let pbi = p.block().id
                    if not endlines[pbi].same_file_and_line(line) {
                        if line == src::no_x_pos {
                            line = endlines[pbi]
                            continue
                        } else {
                            line = src::no_x_pos
                            break
                        }
                    }
                }
                if b.pos.is_stmt() == src::POS_NOT_STMT {
                    b.pos = line
                    endlines[b.id] = line
                    j -= 1
                    continue
                }
                if line == src::no_x_pos or not line.same_file_and_line(b.pos) {
                    b.pos = b.pos.with_is_stmt()
                    if f.pass.debug > 0 {
                        fmt::printf("Mark stmt effectively-empty-block %s %s %s\n", f.name, b, flc(b.pos))
                    }
                }
                endlines[b.id] = b.pos
                j -= 1
                continue
            }
            if b.preds.length() == 0 {
                b.values[first_pos_index].pos = first_pos.with_is_stmt()
                if f.pass.debug > 0 {
                    fmt::printf("Mark stmt entry-block %s %s %s %s\n", f.name, b, b.values[first_pos_index], flc(first_pos))
                }
            } else {
                for p in b.preds {
                    let pbi = p.block().id
                    if not endlines[pbi].same_file_and_line(first_pos) {
                        b.values[first_pos_index].pos = first_pos.with_is_stmt()
                        if f.pass.debug > 0 {
                            fmt::printf("Mark stmt differing-pred %s %s %s %s, different=%s ending %s\n", f.name, b, b.values[first_pos_index], flc(first_pos), p.block(), flc(endlines[pbi]))
                        }
                        break
                    }
                }
            }
            {
                let mutable i = first_pos_index + 1
                while i < b.values.length() {
                    let mutable v = b.values[i]
                    if v.pos.is_stmt() == src::POS_NOT_STMT {
                        i += 1
                        continue
                    }
                    note(v.pos)
                    i = next_good_statement_index(v, i, b)
                    v = b.values[i]
                    if not v.pos.same_file_and_line(first_pos) {
                        if f.pass.debug > 0 {
                            fmt::printf("Mark stmt new line %s %s %s %s prev pos = %s\n", f.name, b, v, flc(v.pos), flc(first_pos))
                        }
                        first_pos = v.pos
                        v.pos = v.pos.with_is_stmt()
                    } else {
                        v.pos = v.pos.with_default_stmt()
                    }
                    i += 1
                }
            }
            if b.pos.is_stmt() != src::POS_NOT_STMT and not b.pos.same_file_and_line(first_pos) {
                if f.pass.debug > 0 {
                    fmt::printf("Mark stmt end of block differs %s %s %s prev pos = %s\n", f.name, b, flc(b.pos), flc(first_pos))
                }
                b.pos = b.pos.with_is_stmt()
                first_pos = b.pos
            }
            endlines[b.id] = first_pos
            j -= 1
        }
    }
    if f.pass.stats & 1 != 0 {
        let mutable entries: FileAndPairs = nil
        for (k, v) in ranges {
            entries = entries.appending(FileAndPair { f: k as int32, lp: v })
        }
        sort::sort(entries)
        let mutable total = 0 as uint64
        let mutable maxfile = 0 as int32
        let mutable minline = 0xffffffff as uint32
        let mutable maxline = 0 as uint32
        for v in entries {
            if f.pass.stats > 1 {
                f.log_stat("file", v.f, "low", v.lp.first, "high", v.lp.last)
            }
            total += (v.lp.last - v.lp.first) as uint64
            if maxfile < v.f {
                maxfile = v.f
            }
            if minline > v.lp.first {
                minline = v.lp.first
            }
            if maxline < v.lp.last {
                maxline = v.lp.last
            }
        }
        f.log_stat("SUM_LINE_RANGE", total, "MAXMIN_LINE_RANGE", maxline - minline, "MAXFILE", maxfile, "NFILES", entries.length())
    }
    f.cached_line_starts = new_xposmap(ranges)
}

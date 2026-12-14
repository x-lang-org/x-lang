// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/syntax/prog.go
module syntax

import strconv
import strings
import unicode
import unicode.utf8

// A Prog is a compiled regular expression program.
export struct Prog {
    export inst: [Inst],
    export start: integer,
    export num_cap: integer,
}

// An InstOp is an instruction opcode.
export type InstOp = uint8

export const INST_ALT: InstOp = 0

export const INST_ALT_MATCH: InstOp = 1

export const INST_CAPTURE: InstOp = 2

export const INST_EMPTY_WIDTH: InstOp = 3

export const INST_MATCH: InstOp = 4

export const INST_FAIL: InstOp = 5

export const INST_NOP: InstOp = 6

export const INST_RUNE: InstOp = 7

export const INST_RUNE1: InstOp = 8

export const INST_RUNE_ANY: InstOp = 9

export const INST_RUNE_ANY_NOT_NL: InstOp = 10

let inst_op_names = [
    "InstAlt", "InstAltMatch", "InstCapture", "InstEmptyWidth", "InstMatch", "InstFail",
    "InstNop", "InstRune", "InstRune1", "InstRuneAny", "InstRuneAnyNotNL"
]

export function (i: InstOp).string() -> string {
    if i as uint >= inst_op_names.length() as uint {
        return ""
    }
    return inst_op_names[i]
}

// An EmptyOp specifies a kind or mixture of zero-width assertions.
export type EmptyOp = uint8

export const EMPTY_BEGIN_LINE: EmptyOp = 1

export const EMPTY_END_LINE: EmptyOp = 2

export const EMPTY_BEGIN_TEXT: EmptyOp = 4

export const EMPTY_END_TEXT: EmptyOp = 8

export const EMPTY_WORD_BOUNDARY: EmptyOp = 16

export const EMPTY_NO_WORD_BOUNDARY: EmptyOp = 32

// empty_op_context returns the zero-width assertions
// satisfied at the position between the characters r1 and r2.
// Passing r1 == -1 indicates that the position is
// at the beginning of the text.
// Passing r2 == -1 indicates that the position is
// at the end of the text.
export function empty_op_context(r1: character, r2: character) -> EmptyOp {
    let mutable op: EmptyOp = EMPTY_NO_WORD_BOUNDARY
    let mutable boundary: byte = 0
    when {
        is_word_char(r1) => {
            boundary = 1
        }
        r1 == '\n' => {
            op |= EMPTY_BEGIN_LINE
        }
        r1 < 0 => {
            op |= EMPTY_BEGIN_TEXT | EMPTY_BEGIN_LINE
        }
    }
    when {
        is_word_char(r2) => {
            boundary ^= 1
        }
        r2 == '\n' => {
            op |= EMPTY_END_LINE
        }
        r2 < 0 => {
            op |= EMPTY_END_TEXT | EMPTY_END_LINE
        }
    }
    if boundary != 0 {
        op ^= EMPTY_WORD_BOUNDARY | EMPTY_NO_WORD_BOUNDARY
    }
    return op
}

// is_word_char reports whether r is considered a “word character”
// during the evaluation of the \b and \B zero-width assertions.
// These assertions are ASCII-only: the word characters are [A-Za-z0-9_].
export function is_word_char(r: character) -> boolean {
    return ('a' <= r and r <= 'z') or ('A' <= r and r <= 'Z') or ('0' <= r and r <= '9') or r == '_'
}

// An Inst is a single instruction in a regular expression program.
export struct Inst {
    export op: InstOp,
    export out: uint32,
    export arg: uint32,
    export rune: [character],
}

export function (p: &Prog).string() -> string {
    let mutable b = strings::Builder {}
    dump_prog(&b, p)
    return b.string()
}

// Prog.skip_nop follows any no-op or capturing instructions.
function (mutable p: &Prog).skip_nop(pc: uint32) -> &Inst {
    let mutable i = &p.inst[pc]
    while i.op == INST_NOP or i.op == INST_CAPTURE {
        i = &p.inst[i.out]
    }
    return i
}

// Inst.op_inner returns i.Op but merges all the Rune special cases into InstRune
function (i: &Inst).op_inner() -> InstOp {
    let mutable op = i.op
    when op is {
        INST_RUNE1 | INST_RUNE_ANY | INST_RUNE_ANY_NOT_NL => {
            op = INST_RUNE
        }
    }
    return op
}

// Prog.prefix returns a literal string that all matches for the
// regexp must start with. Complete is true if the prefix
// is the entire match.
export function (mutable p: &Prog).prefix() -> (string, boolean) {
    let mutable i = p.skip_nop(p.start as uint32)
    if i.op_inner() != INST_RUNE or i.rune.length() != 1 {
        return ("", i.op == INST_MATCH)
    }
    let mutable buf = strings::Builder {}
    while i.op_inner() == INST_RUNE and i.rune.length() == 1 and (i.arg as Flags) & FOLD_CASE == 0 and i.rune[0] != utf8::RUNE_ERROR {
        buf.write_rune(i.rune[0])
        i = p.skip_nop(i.out)
    }
    return (buf.string(), i.op == INST_MATCH)
}

// Prog.start_cond returns the leading empty-width conditions that must
// be true in any match. It returns ^EmptyOp(0) if no matches are possible.
export function (mutable p: &Prog).start_cond() -> EmptyOp {
    let mutable flag: EmptyOp = 0
    let mutable pc = p.start as uint32
    let mutable i = &p.inst[pc]
    label 'loop:
    loop {
        when i.op is {
            INST_EMPTY_WIDTH => {
                flag |= i.arg as EmptyOp
            }
            INST_FAIL => {
                return ~(0 as EmptyOp)
            }
            INST_CAPTURE | INST_NOP => {
            }
            _ => {
                break 'loop
            }
        }
        pc = i.out
        i = &p.inst[pc]
    }
    return flag
}

const NO_MATCH = -1

// Inst.match_rune reports whether the instruction matches (and consumes) r.
// It should only be called when i.Op == `INST_RUNE`.
export function (mutable i: &Inst).match_rune(r: character) -> boolean {
    return i.match_rune_pos(r) != NO_MATCH
}

// Inst.match_rune_pos checks whether the instruction matches (and consumes) r.
// If so, MatchRunePos returns the index of the matching character pair
// (or, when i.Rune.length() == 1, character singleton).
// If not, MatchRunePos returns -1.
// MatchRunePos should only be called when i.Op == `INST_RUNE`.
export function (i: &Inst).match_rune_pos(r: character) -> integer {
    let rune_val = i.rune
    when rune_val.length() is {
        0 => {
            return NO_MATCH
        }
        1 => {
            let r0 = rune_val[0]
            if r == r0 {
                return 0
            }
            if (i.arg as Flags) & FOLD_CASE != 0 {
                {
                    let mutable r1 = unicode::simple_fold(r0)
                    while r1 != r0 {
                        if r == r1 {
                            return 0
                        }
                        r1 = unicode::simple_fold(r1)
                    }
                }
            }
            return NO_MATCH
        }
        2 => {
            if r >= rune_val[0] and r <= rune_val[1] {
                return 0
            }
            return NO_MATCH
        }
        4 | 6 | 8 => {
            {
                let mutable j = 0
                while j < rune_val.length() {
                    if r < rune_val[j] {
                        return NO_MATCH
                    }
                    if r <= rune_val[j + 1] {
                        return j / 2
                    }
                    j += 2
                }
            }
            return NO_MATCH
        }
    }
    let mutable lo = 0
    let mutable hi = rune_val.length() / 2
    while lo < hi {
        let m = (((lo + hi) as uint) >> 1) as integer
        {
            let c = rune_val[2 * m]
            if c <= r {
                if r <= rune_val[2 * m + 1] {
                    return m
                }
                lo = m + 1
            } else {
                hi = m
            }
        }
    }
    return NO_MATCH
}

// Inst.match_empty_width reports whether the instruction matches
// an empty string between the characters before and after.
// It should only be called when i.Op == `INST_EMPTY_WIDTH`.
export function (i: &Inst).match_empty_width(before: character, after: character) -> boolean {
    when i.arg as EmptyOp is {
        EMPTY_BEGIN_LINE => {
            return before == '\n' or before == -1
        }
        EMPTY_END_LINE => {
            return after == '\n' or after == -1
        }
        EMPTY_BEGIN_TEXT => {
            return before == -1
        }
        EMPTY_END_TEXT => {
            return after == -1
        }
        EMPTY_WORD_BOUNDARY => {
            return is_word_char(before) != is_word_char(after)
        }
        EMPTY_NO_WORD_BOUNDARY => {
            return is_word_char(before) == is_word_char(after)
        }
    }
    panic("unknown empty width arg")
}

export function (i: &Inst).string() -> string {
    let mutable b = strings::Builder {}
    dump_inst(&b, i)
    return b.string()
}

function bw(mutable b: &strings::Builder, args: [string]...) {
    for s in args {
        b.write_string(s)
    }
}

function dump_prog(mutable b: &strings::Builder, mutable p: &Prog) {
    for j in 0..<p.inst.length() {
        let i = &p.inst[j]
        let mutable pc = strconv::itoa(j)
        if pc.length() < 3 {
            b.write_string("   "[pc.length()..])
        }
        if j == p.start {
            pc += "*"
        }
        bw(b, pc, "\t")
        dump_inst(b, i)
        bw(b, "\n")
    }
}

function u32(i: uint32) -> string {
    return strconv::format_uint(i as uint64, 10)
}

function dump_inst(b: &strings::Builder, i: &Inst) {
    when i.op is {
        INST_ALT => {
            bw(b, "alt -> ", u32(i.out), ", ", u32(i.arg))
        }
        INST_ALT_MATCH => {
            bw(b, "altmatch -> ", u32(i.out), ", ", u32(i.arg))
        }
        INST_CAPTURE => {
            bw(b, "cap ", u32(i.arg), " -> ", u32(i.out))
        }
        INST_EMPTY_WIDTH => {
            bw(b, "empty ", u32(i.arg), " -> ", u32(i.out))
        }
        INST_MATCH => {
            bw(b, "match")
        }
        INST_FAIL => {
            bw(b, "fail")
        }
        INST_NOP => {
            bw(b, "nop -> ", u32(i.out))
        }
        INST_RUNE => {
            if i.rune == nil {
                bw(b, "rune <nil>")
            }
            bw(b, "rune ", strconv::quote_to_ascii(i.rune as string))
            if (i.arg as Flags) & FOLD_CASE != 0 {
                bw(b, "/i")
            }
            bw(b, " -> ", u32(i.out))
        }
        INST_RUNE1 => {
            bw(b, "rune1 ", strconv::quote_to_ascii(i.rune as string), " -> ", u32(i.out))
        }
        INST_RUNE_ANY => {
            bw(b, "any -> ", u32(i.out))
        }
        INST_RUNE_ANY_NOT_NL => {
            bw(b, "anynotnl -> ", u32(i.out))
        }
    }
}

// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/regexp/onepass.x
module regexp

import regexp.syntax
import slices
import strings
import unicode
import unicode.utf8

// A onePassProg is a compiled one-pass regular expression program.
// It is the same as syntax.Prog except for the use of onePassInst.
struct OnePassProg {
    export inst: [OnePassInst],
    export start: integer,
    export num_cap: integer,
}

// A onePassInst is a single instruction in a one-pass regular expression program.
// It is the same as syntax.Inst except for the new 'Next' field.
struct OnePassInst {
    export inst: syntax::Inst,
    export next: [uint32],
}

export function (self_recv: &OnePassInst).match_empty_width(before: int32, after: int32) -> boolean {
    return self_recv.inst.match_empty_width(before, after)
}

export function (self_recv: &OnePassInst).match_rune(r: int32) -> boolean {
    return self_recv.inst.match_rune(r)
}

export function (self_recv: &OnePassInst).match_rune_pos(r: int32) -> integer {
    return self_recv.inst.match_rune_pos(r)
}

export function (self_recv: &OnePassInst).string() -> string {
    return self_recv.inst.string()
}

// one_pass_prefix returns a literal string that all matches for the
// regexp must start with. Complete is true if the prefix
// is the entire match. Pc is the index of the last character instruction
// in the string. The onePassPrefix skips over the mandatory
// EmptyBeginText.
function one_pass_prefix(mutable p: &syntax::Prog) -> (string, boolean, uint32) {
    let mutable complete: boolean = false
    let mutable pc: uint32 = 0
    let mutable i = &p.inst[p.start]
    if i.op != syntax::INST_EMPTY_WIDTH or (i.arg as syntax::EmptyOp) & syntax::EMPTY_BEGIN_TEXT == 0 {
        return ("", i.op == syntax::INST_MATCH, p.start as uint32)
    }
    pc = i.out
    i = &p.inst[pc]
    while i.op == syntax::INST_NOP {
        pc = i.out
        i = &p.inst[pc]
    }
    if iop(i) != syntax::INST_RUNE or i.rune.length() != 1 {
        return ("", i.op == syntax::INST_MATCH, p.start as uint32)
    }
    let mutable buf = strings::Builder {}
    while iop(i) == syntax::INST_RUNE and i.rune.length() == 1 and (i.arg as syntax::Flags) & syntax::FOLD_CASE == 0 and i.rune[0] != utf8::RUNE_ERROR {
        buf.write_rune(i.rune[0])
        (pc, i) = (i.out, &p.inst[i.out])
    }
    if i.op == syntax::INST_EMPTY_WIDTH and (i.arg as syntax::EmptyOp) & syntax::EMPTY_END_TEXT != 0 and p.inst[i.out].op == syntax::INST_MATCH {
        complete = true
    }
    return (buf.string(), complete, pc)
}

// one_pass_next selects the next actionable state of the prog, based on the input character.
// It should only be called when i.Op == InstAlt or InstAltMatch, and from the one-pass machine.
// One of the alternates may ultimately lead without input to end of line. If the instruction
// is InstAltMatch the path to the InstMatch is in i.Out, the normal node in i.Next.
function one_pass_next(mutable i: &OnePassInst, r: character) -> uint32 {
    let next = i.inst.match_rune_pos(r)
    if next >= 0 {
        return i.next[next]
    }
    if i.inst.op == syntax::INST_ALT_MATCH {
        return i.inst.out
    }
    return 0
}

function iop(i: &syntax::Inst) -> syntax::InstOp {
    let mutable op = i.op
    when op is {
        syntax::INST_RUNE1 | syntax::INST_RUNE_ANY | syntax::INST_RUNE_ANY_NOT_NL => {
            op = syntax::INST_RUNE
        }
    }
    return op
}

// Sparse Array implementation is used as a queueOnePass.
struct QueueOnePass {
    sparse: [uint32],
    dense: [uint32],
    size: uint32,
    next_index: uint32,
}

function (q: &QueueOnePass).empty() -> boolean {
    return q.next_index >= q.size
}

function (mutable q: &QueueOnePass).next() -> uint32 {
    let mutable n: uint32 = 0
    n = q.dense[q.next_index]
    q.next_index += 1
    return n
}

function (mutable q: &QueueOnePass).clear() {
    q.size = 0
    q.next_index = 0
}

function (q: &QueueOnePass).contains(u: uint32) -> boolean {
    if u >= q.sparse.length() as uint32 {
        return false
    }
    return q.sparse[u] < q.size and q.dense[q.sparse[u]] == u
}

function (mutable q: &QueueOnePass).insert(u: uint32) {
    if not q.contains(u) {
        q.insert_new(u)
    }
}

function (mutable q: &QueueOnePass).insert_new(u: uint32) {
    if u >= q.sparse.length() as uint32 {
        return
    }
    q.sparse[u] = q.size
    q.dense[q.size] = u
    q.size += 1
}

function new_queue(size: integer) -> &QueueOnePass {
    return &QueueOnePass { sparse: ([uint32])::with_length(size), dense: ([uint32])::with_length(size) }
}

// mergeRuneSets merges two non-intersecting runesets, and returns the merged result,
// and a NextIp array. The idea is that if a character matches the OnePassRunes at index
// i, NextIp[i/2] is the target. If the input sets intersect, an empty runeset and a
// NextIp array with the single element mergeFailed is returned.
// The code assumes that both inputs contain ordered and non-intersecting character pairs.
const MERGE_FAILED = 0xffffffff as uint32

let no_rune = ([character])::with_length(0)

let no_next: [uint32] = [MERGE_FAILED]

function merge_rune_sets(left_runes: &[character], right_runes: &[character], left_pc: uint32, right_pc: uint32) -> ([character], [uint32]) {
    let left_len = (*left_runes).length()
    let right_len = (*right_runes).length()
    if left_len & 0x1 != 0 or right_len & 0x1 != 0 {
        panic("mergeRuneSets odd length []rune")
    }
    let mutable lx: integer = 0
    let mutable rx: integer = 0
    let mutable merged = ([character])::with_length(0)
    let mutable next = ([uint32])::with_length(0)
    let mutable ok = true
    defer function() {
        if not ok {
            merged = nil
            next = nil
        }
    }()
    let mutable ix = -1
    let extend = function(mutable new_low: &integer, new_array: &[character], pc: uint32) -> boolean {
        if ix > 0 and (*new_array)[*new_low] <= merged[ix] {
            return false
        }
        merged = merged.appending_all([(*new_array)[*new_low], (*new_array)[*new_low + 1]])
        *new_low += 2
        ix += 2
        next = next.appending(pc)
        return true
    }
    while lx < left_len or rx < right_len {
        when {
            rx >= right_len => {
                ok = extend(&lx, left_runes, left_pc)
            }
            lx >= left_len => {
                ok = extend(&rx, right_runes, right_pc)
            }
            (*right_runes)[rx] < (*left_runes)[lx] => {
                ok = extend(&rx, right_runes, right_pc)
            }
            _ => {
                ok = extend(&lx, left_runes, left_pc)
            }
        }
        if not ok {
            return (no_rune, no_next)
        }
    }
    return (merged, next)
}

// cleanup_one_pass drops working memory, and restores certain shortcut instructions.
function cleanup_one_pass(mutable prog: &OnePassProg, original: &syntax::Prog) {
    for (ix, inst_original) in original.inst {
        when inst_original.op is {
            syntax::INST_ALT | syntax::INST_ALT_MATCH | syntax::INST_RUNE => {
            }
            syntax::INST_CAPTURE | syntax::INST_EMPTY_WIDTH | syntax::INST_NOP | syntax::INST_MATCH | syntax::INST_FAIL => {
                prog.inst[ix].next = nil
            }
            syntax::INST_RUNE1 | syntax::INST_RUNE_ANY | syntax::INST_RUNE_ANY_NOT_NL => {
                prog.inst[ix].next = nil
                prog.inst[ix] = OnePassInst { inst: inst_original }
            }
        }
    }
}

// one_pass_copy creates a copy of the original Prog, as we'll be modifying it.
function one_pass_copy(prog: &syntax::Prog) -> &OnePassProg {
    let mutable p = &OnePassProg { start: prog.start, num_cap: prog.num_cap, inst: ([OnePassInst])::with_length(prog.inst.length()) }
    for (i, inst) in prog.inst {
        p.inst[i] = OnePassInst { inst: inst }
    }
    for pc in 0..<p.inst.length() {
        when p.inst[pc].inst.op is {
            syntax::INST_ALT | syntax::INST_ALT_MATCH => {
                let mutable p_a_other = &p.inst[pc].inst.out
                let mutable p_a_alt = &p.inst[pc].inst.arg
                let mutable inst_alt = p.inst[*p_a_alt]
                if not (inst_alt.inst.op == syntax::INST_ALT or inst_alt.inst.op == syntax::INST_ALT_MATCH) {
                    (p_a_alt, p_a_other) = (p_a_other, p_a_alt)
                    inst_alt = p.inst[*p_a_alt]
                    if not (inst_alt.inst.op == syntax::INST_ALT or inst_alt.inst.op == syntax::INST_ALT_MATCH) {
                        continue
                    }
                }
                let inst_other = p.inst[*p_a_other]
                if inst_other.inst.op == syntax::INST_ALT or inst_other.inst.op == syntax::INST_ALT_MATCH {
                    continue
                }
                let mutable p_b_alt = &p.inst[*p_a_alt].inst.out
                let mutable p_b_other = &p.inst[*p_a_alt].inst.arg
                let mutable patch = false
                if inst_alt.inst.out == pc as uint32 {
                    patch = true
                } else if inst_alt.inst.arg == pc as uint32 {
                    patch = true
                    (p_b_alt, p_b_other) = (p_b_other, p_b_alt)
                }
                if patch {
                    *p_b_alt = *p_a_other
                }
                if *p_a_other == *p_b_alt {
                    *p_a_alt = *p_b_other
                }
            }
            _ => {
                continue
            }
        }
    }
    return p
}

let any_rune_not_nl: [character] = [0, '\n' - 1, '\n' + 1, unicode::MAX_RUNE]

let any_rune: [character] = [0, unicode::MAX_RUNE]

// make_one_pass creates a onepass Prog, if possible. It is possible if at any alt,
// the match engine can always tell which branch to take. The routine may modify
// p if it is turned into a onepass Prog. If it isn't possible for this to be a
// onepass Prog, the Prog nil is returned. makeOnePass is recursive
// to the size of the Prog.
function make_one_pass(mutable p: &OnePassProg) -> &OnePassProg {
    if p.inst.length() >= 1000 {
        return nil
    }
    let mutable inst_queue = new_queue(p.inst.length())
    let mutable visit_queue = new_queue(p.inst.length())
    let mutable check: (uint32, [boolean]) -> boolean = nil
    let mutable one_pass_runes = ([[character]])::with_length(p.inst.length())
    check = function(pc: uint32, mutable m: [boolean]) -> boolean {
        let mutable ok: boolean = false
        ok = true
        let mutable inst = &p.inst[pc]
        if visit_queue.contains(pc) {
            return ok
        }
        visit_queue.insert(pc)
        when inst.inst.op is {
            syntax::INST_ALT | syntax::INST_ALT_MATCH => {
                ok = check(inst.inst.out, m) and check(inst.inst.arg, m)
                let mutable match_out = m[inst.inst.out]
                let mutable match_arg = m[inst.inst.arg]
                if match_out and match_arg {
                    ok = false
                    break
                }
                if match_arg {
                    (inst.inst.out, inst.inst.arg) = (inst.inst.arg, inst.inst.out)
                    (match_out, match_arg) = (match_arg, match_out)
                }
                if match_out {
                    m[pc] = true
                    inst.inst.op = syntax::INST_ALT_MATCH
                }
                (one_pass_runes[pc], inst.next) = merge_rune_sets(&one_pass_runes[inst.inst.out], &one_pass_runes[inst.inst.arg], inst.inst.out, inst.inst.arg)
                if inst.next.length() > 0 and inst.next[0] == MERGE_FAILED {
                    ok = false
                    break
                }
            }
            syntax::INST_CAPTURE | syntax::INST_NOP => {
                ok = check(inst.inst.out, m)
                m[pc] = m[inst.inst.out]
                one_pass_runes[pc] = ([character])::with_length(0).extend(one_pass_runes[inst.inst.out])
                inst.next = ([uint32])::with_length(one_pass_runes[pc].length() / 2 + 1)
                for i in 0..<inst.next.length() {
                    inst.next[i] = inst.inst.out
                }
            }
            syntax::INST_EMPTY_WIDTH => {
                ok = check(inst.inst.out, m)
                m[pc] = m[inst.inst.out]
                one_pass_runes[pc] = ([character])::with_length(0).extend(one_pass_runes[inst.inst.out])
                inst.next = ([uint32])::with_length(one_pass_runes[pc].length() / 2 + 1)
                for i in 0..<inst.next.length() {
                    inst.next[i] = inst.inst.out
                }
            }
            syntax::INST_MATCH | syntax::INST_FAIL => {
                m[pc] = inst.inst.op == syntax::INST_MATCH
            }
            syntax::INST_RUNE => {
                m[pc] = false
                if inst.next.length() > 0 {
                    break
                }
                inst_queue.insert(inst.inst.out)
                if inst.inst.rune.length() == 0 {
                    one_pass_runes[pc] = ([character])::with_length(0)
                    inst.next = [inst.inst.out]
                    break
                }
                let mutable runes = ([character])::with_length(0)
                if inst.inst.rune.length() == 1 and (inst.inst.arg as syntax::Flags) & syntax::FOLD_CASE != 0 {
                    let r0 = inst.inst.rune[0]
                    runes = runes.appending_all([r0, r0])
                    {
                        let mutable r1 = unicode::simple_fold(r0)
                        while r1 != r0 {
                            runes = runes.appending_all([r1, r1])
                            r1 = unicode::simple_fold(r1)
                        }
                    }
                    slices::sort(runes)
                } else {
                    runes = runes.extend(inst.inst.rune)
                }
                one_pass_runes[pc] = runes
                inst.next = ([uint32])::with_length(one_pass_runes[pc].length() / 2 + 1)
                for i in 0..<inst.next.length() {
                    inst.next[i] = inst.inst.out
                }
                inst.inst.op = syntax::INST_RUNE
            }
            syntax::INST_RUNE1 => {
                m[pc] = false
                if inst.next.length() > 0 {
                    break
                }
                inst_queue.insert(inst.inst.out)
                let mutable runes = ([character])::with_length(0)
                if (inst.inst.arg as syntax::Flags) & syntax::FOLD_CASE != 0 {
                    let r0 = inst.inst.rune[0]
                    runes = runes.appending_all([r0, r0])
                    {
                        let mutable r1 = unicode::simple_fold(r0)
                        while r1 != r0 {
                            runes = runes.appending_all([r1, r1])
                            r1 = unicode::simple_fold(r1)
                        }
                    }
                    slices::sort(runes)
                } else {
                    runes = runes.appending_all([inst.inst.rune[0], inst.inst.rune[0]])
                }
                one_pass_runes[pc] = runes
                inst.next = ([uint32])::with_length(one_pass_runes[pc].length() / 2 + 1)
                for i in 0..<inst.next.length() {
                    inst.next[i] = inst.inst.out
                }
                inst.inst.op = syntax::INST_RUNE
            }
            syntax::INST_RUNE_ANY => {
                m[pc] = false
                if inst.next.length() > 0 {
                    break
                }
                inst_queue.insert(inst.inst.out)
                one_pass_runes[pc] = ([character])::with_length(0).extend(any_rune)
                inst.next = [inst.inst.out]
            }
            syntax::INST_RUNE_ANY_NOT_NL => {
                m[pc] = false
                if inst.next.length() > 0 {
                    break
                }
                inst_queue.insert(inst.inst.out)
                one_pass_runes[pc] = ([character])::with_length(0).extend(any_rune_not_nl)
                inst.next = ([uint32])::with_length(one_pass_runes[pc].length() / 2 + 1)
                for i in 0..<inst.next.length() {
                    inst.next[i] = inst.inst.out
                }
            }
        }
        return ok
    }
    inst_queue.clear()
    inst_queue.insert(p.start as uint32)
    let m = ([boolean])::with_length(p.inst.length())
    while not inst_queue.empty() {
        visit_queue.clear()
        let pc = inst_queue.next()
        if not check(pc, m) {
            p = nil
            break
        }
    }
    if p != nil {
        for i in 0..<p.inst.length() {
            p.inst[i].inst.rune = one_pass_runes[i]
        }
    }
    return p
}

// compile_one_pass returns a new *syntax.Prog suitable for onePass execution if the original Prog
// can be recharacterized as a one-pass regexp program, or syntax.nil if the
// Prog cannot be converted. For a one pass prog, the fundamental condition that must
// be true is: at any InstAlt, there must be no ambiguity about what branch to  take.
function compile_one_pass(prog: &syntax::Prog) -> &OnePassProg {
    let mutable p: &OnePassProg = nil
    if prog.start == 0 {
        return nil
    }
    if prog.inst[prog.start].op != syntax::INST_EMPTY_WIDTH or (prog.inst[prog.start].arg as syntax::EmptyOp) & syntax::EMPTY_BEGIN_TEXT != syntax::EMPTY_BEGIN_TEXT {
        return nil
    }
    let mutable has_alt = false
    for inst in prog.inst {
        if inst.op == syntax::INST_ALT or inst.op == syntax::INST_ALT_MATCH {
            has_alt = true
            break
        }
    }
    for inst in prog.inst {
        let op_out = prog.inst[inst.out].op
        when inst.op is {
            syntax::INST_ALT | syntax::INST_ALT_MATCH => {
                if op_out == syntax::INST_MATCH or prog.inst[inst.arg].op == syntax::INST_MATCH {
                    return nil
                }
            }
            syntax::INST_EMPTY_WIDTH => {
                if op_out == syntax::INST_MATCH {
                    if (inst.arg as syntax::EmptyOp) & syntax::EMPTY_END_TEXT == syntax::EMPTY_END_TEXT {
                        continue
                    }
                    return nil
                }
            }
            _ => {
                if op_out == syntax::INST_MATCH and has_alt {
                    return nil
                }
            }
        }
    }
    p = one_pass_copy(prog)
    p = make_one_pass(p)
    if p != nil {
        cleanup_one_pass(p, prog)
    }
    return p
}

// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// backtrack is a regular expression search with submatch
// tracking for small regular expressions and texts. It allocates
// a bit vector with (length of input) * (length of prog) bits,
// to make sure it never explores the same (character position, instruction)
// state multiple times. This limits the search to run in time linear in
// the length of the test.
//
// backtrack is a fast replacement for the NFA code on small
// regexps when onepass cannot be used.

// Translated from go1.27.5 src/regexp/backtrack.go
module regexp

import regexp.syntax
import sync

// A job is an entry on the backtracker's job stack. It holds
// the instruction pc and the position in the input.
struct Job {
    pc: uint32,
    arg: boolean,
    pos: integer,
}

const VISITED_BITS = 32

const MAX_BACKTRACK_PROG = 500

const MAX_BACKTRACK_VECTOR = 256 * 1024

// BitState holds state for the backtracker.
struct BitState {
    end: integer,
    cap: [integer],
    matchcap: [integer],
    jobs: [Job],
    visited: [uint32],
    inputs: Inputs,
}

let mutable bit_state_pool = sync::Pool {}

function new_bit_state() -> &BitState {
    let (mutable b, ok) = try_as<&BitState>(bit_state_pool.get())
    if not ok {
        b = &BitState {}
    }
    return b
}

function free_bit_state(mutable b: &BitState) {
    b.inputs.clear()
    bit_state_pool.put(b)
}

// max_bit_state_len returns the maximum length of a string to search with
// the backtracker using prog.
function max_bit_state_len(prog: &syntax::Prog) -> integer {
    if not should_backtrack(prog) {
        return 0
    }
    return MAX_BACKTRACK_VECTOR / prog.inst.length()
}

// should_backtrack reports whether the program is too
// long for the backtracker to run.
function should_backtrack(prog: &syntax::Prog) -> boolean {
    return prog.inst.length() <= MAX_BACKTRACK_PROG
}

// BitState.reset resets the state of the backtracker.
// end is the end position in the input.
// ncap is the number of captures.
function (mutable b: &BitState).reset(prog: &syntax::Prog, end: integer, ncap: integer) {
    b.end = end
    if b.jobs.capacity() == 0 {
        b.jobs = ([Job])::with_capacity(256)
    } else {
        b.jobs = b.jobs[..<0]
    }
    let visited_size = (prog.inst.length() * (end + 1) + VISITED_BITS - 1) / VISITED_BITS
    if b.visited.capacity() < visited_size {
        b.visited = ([uint32])::with_length_and_capacity(visited_size, MAX_BACKTRACK_VECTOR / VISITED_BITS)
    } else {
        b.visited = b.visited[..<visited_size]
        b.visited.clear()
    }
    if b.cap.capacity() < ncap {
        b.cap = ([integer])::with_length(ncap)
    } else {
        b.cap = b.cap[..<ncap]
    }
    for i in 0..<b.cap.length() {
        b.cap[i] = -1
    }
    if b.matchcap.capacity() < ncap {
        b.matchcap = ([integer])::with_length(ncap)
    } else {
        b.matchcap = b.matchcap[..<ncap]
    }
    for i in 0..<b.matchcap.length() {
        b.matchcap[i] = -1
    }
}

// BitState.should_visit reports whether the combination of (pc, pos) has not
// been visited yet.
function (mutable b: &BitState).should_visit(pc: uint32, pos: integer) -> boolean {
    let n = ((pc as integer) * (b.end + 1) + pos) as uint
    if b.visited[n / VISITED_BITS] & (1 << (n & (VISITED_BITS - 1))) != 0 {
        return false
    }
    b.visited[n / VISITED_BITS] |= 1 << (n & (VISITED_BITS - 1))
    return true
}

// BitState.push pushes (pc, pos, arg) onto the job stack if it should be
// visited.
function (mutable b: &BitState).push(re: &Regexp, pc: uint32, pos: integer, arg: boolean) {
    if re.prog.inst[pc].op != syntax::INST_FAIL and (arg or b.should_visit(pc, pos)) {
        b.jobs = b.jobs.appending(Job { pc: pc, arg: arg, pos: pos })
    }
}

// Regexp.try_backtrack runs a backtracking search starting at pos.
function (mutable re: &Regexp).try_backtrack(mutable b: &BitState, i: Input, pc: uint32, pos: integer) -> boolean {
    let longest = re.longest_field
    b.push(re, pc, pos, false)
    while b.jobs.length() > 0 {
        let l = b.jobs.length() - 1
        let mutable pc = b.jobs[l].pc
        let mutable pos = b.jobs[l].pos
        let mutable arg = b.jobs[l].arg
        b.jobs = b.jobs[..<l]
        jump 'skip
        label 'check_and_loop:
        if not b.should_visit(pc, pos) {
            continue
        }
        label 'skip:
        let mutable inst = &re.prog.inst[pc]
        when inst.op is {
            syntax::INST_FAIL => {
                panic("unexpected InstFail")
            }
            syntax::INST_ALT => {
                if arg {
                    arg = false
                    pc = inst.arg
                    jump 'check_and_loop
                } else {
                    b.push(re, pc, pos, true)
                    pc = inst.out
                    jump 'check_and_loop
                }
            }
            syntax::INST_ALT_MATCH => {
                when re.prog.inst[inst.out].op is {
                    syntax::INST_RUNE | syntax::INST_RUNE1 | syntax::INST_RUNE_ANY | syntax::INST_RUNE_ANY_NOT_NL => {
                        b.push(re, inst.arg, pos, false)
                        pc = inst.arg
                        pos = b.end
                        jump 'check_and_loop
                    }
                }
                b.push(re, inst.out, b.end, false)
                pc = inst.out
                jump 'check_and_loop
            }
            syntax::INST_RUNE => {
                let (r, width) = i.step(pos)
                if not inst.match_rune(r) {
                    continue
                }
                pos += width
                pc = inst.out
                jump 'check_and_loop
            }
            syntax::INST_RUNE1 => {
                let (r, width) = i.step(pos)
                if r != inst.rune[0] {
                    continue
                }
                pos += width
                pc = inst.out
                jump 'check_and_loop
            }
            syntax::INST_RUNE_ANY_NOT_NL => {
                let (r, width) = i.step(pos)
                if r == '\n' or r == END_OF_TEXT {
                    continue
                }
                pos += width
                pc = inst.out
                jump 'check_and_loop
            }
            syntax::INST_RUNE_ANY => {
                let (r, width) = i.step(pos)
                if r == END_OF_TEXT {
                    continue
                }
                pos += width
                pc = inst.out
                jump 'check_and_loop
            }
            syntax::INST_CAPTURE => {
                if arg {
                    b.cap[inst.arg] = pos
                    continue
                } else {
                    if inst.arg < b.cap.length() as uint32 {
                        b.push(re, pc, b.cap[inst.arg], true)
                        b.cap[inst.arg] = pos
                    }
                    pc = inst.out
                    jump 'check_and_loop
                }
            }
            syntax::INST_EMPTY_WIDTH => {
                let flag = i.context(pos)
                if not flag.match(inst.arg as syntax::EmptyOp) {
                    continue
                }
                pc = inst.out
                jump 'check_and_loop
            }
            syntax::INST_NOP => {
                pc = inst.out
                jump 'check_and_loop
            }
            syntax::INST_MATCH => {
                if b.cap.length() == 0 {
                    return true
                }
                if b.cap.length() > 1 {
                    b.cap[1] = pos
                }
                {
                    let old = b.matchcap[1]
                    if old == -1 or (longest and pos > 0 and pos > old) {
                        b.matchcap.copy_from(b.cap)
                    }
                }
                if not longest {
                    return true
                }
                if pos == b.end {
                    return true
                }
                continue
            }
            _ => {
                panic("bad inst")
            }
        }
    }
    return longest and b.matchcap.length() > 1 and b.matchcap[1] >= 0
}

// Regexp.backtrack runs a backtracking search of prog on the input starting at pos.
function (mutable re: &Regexp).backtrack(ib: [byte], is: string, mutable pos: integer, ncap: integer, mutable dst_cap: [integer]) -> [integer] {
    let start_cond = re.cond
    if start_cond == ~(0 as syntax::EmptyOp) {
        return nil
    }
    if start_cond & syntax::EMPTY_BEGIN_TEXT != 0 and pos != 0 {
        return nil
    }
    let mutable b = new_bit_state()
    let (i, end) = b.inputs.init(nil, ib, is)
    b.reset(re.prog, end, ncap)
    if start_cond & syntax::EMPTY_BEGIN_TEXT != 0 {
        if b.cap.length() > 0 {
            b.cap[0] = pos
        }
        if not re.try_backtrack(b, i, re.prog.start as uint32, pos) {
            free_bit_state(b)
            return nil
        }
    } else {
        let mutable width = -1
        while pos <= end and width != 0 {
            if re.prefix.length() > 0 {
                let advance = i.index(re, pos)
                if advance < 0 {
                    free_bit_state(b)
                    return nil
                }
                pos += advance
            }
            if b.cap.length() > 0 {
                b.cap[0] = pos
            }
            if re.try_backtrack(b, i, re.prog.start as uint32, pos) {
                jump 'match
            }
            (_, width) = i.step(pos)
            pos += width
        }
        free_bit_state(b)
        return nil
    }
    label 'match:
    dst_cap = dst_cap.extend(b.matchcap)
    free_bit_state(b)
    return dst_cap
}

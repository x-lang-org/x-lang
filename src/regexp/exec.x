// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/exec.go
module regexp

import io
import regexp.syntax
import sync

// A queue is a 'sparse array' holding pending threads of execution.
// See https://research.swtch.com/2008/03/using-uninitialized-memory-for-fun-and.html
struct Queue {
    sparse: [uint32],
    dense: [Entry],
}

// An entry is an entry on a queue.
// It holds both the instruction pc and the actual thread.
// Some queue entries are just place holders so that the machine
// knows it has considered that pc. Such entries have t == nil.
struct Entry {
    pc: uint32,
    t: &Thread,
}

// A thread is the state of a single path through the machine:
// an instruction and a corresponding capture array.
// See https://swtch.com/~rsc/regexp/regexp2.html
struct Thread {
    inst: &syntax::Inst,
    cap: [integer],
}

// A machine holds all the state during an NFA simulation for p.
struct Machine {
    re: &Regexp,
    p: &syntax::Prog,
    q0: Queue,
    q1: Queue,
    pool: [&Thread],
    matched: boolean,
    matchcap: [integer],
    inputs: Inputs,
}

struct Inputs {
    bytes: InputBytes,
    string: InputString,
    reader: InputReader,
}

function (mutable i: &Inputs).new_bytes(b: [byte]) -> Input {
    i.bytes.str = b
    return &i.bytes
}

function (mutable i: &Inputs).new_string(s: string) -> Input {
    i.string.str = s
    return &i.string
}

function (mutable i: &Inputs).new_reader(r: io::RuneReader) -> Input {
    i.reader.r = r
    i.reader.at_eot = false
    i.reader.pos = 0
    return &i.reader
}

function (mutable i: &Inputs).clear() {
    if i.bytes.str != nil {
        i.bytes.str = nil
    } else if i.reader.r != nil {
        i.reader.r = nil
    } else {
        i.string.str = ""
    }
}

function (mutable i: &Inputs).init(r: io::RuneReader, b: [byte], s: string) -> (Input, integer) {
    if r != nil {
        return (i.new_reader(r), 0)
    }
    if b != nil {
        return (i.new_bytes(b), b.length())
    }
    return (i.new_string(s), s.length())
}

function (mutable m: &Machine).init(ncap: integer) {
    for t in m.pool {
        t.cap = t.cap[..<ncap]
    }
    m.matchcap = m.matchcap[..<ncap]
}

// Machine.alloc allocates a new thread with the given instruction.
// It uses the free pool if possible.
function (mutable m: &Machine).alloc(i: &syntax::Inst) -> &Thread {
    let mutable t: &Thread = nil
    {
        let n = m.pool.length()
        if n > 0 {
            t = m.pool[n - 1]
            m.pool = m.pool[..<n - 1]
        } else {
            t = &Thread {}
            t.cap = ([integer])::with_length_and_capacity(m.matchcap.length(), m.matchcap.capacity())
        }
    }
    t.inst = i
    return t
}

// A lazyFlag is a lazily-evaluated syntax.EmptyOp,
// for checking zero-width flags like ^ $ \A \z \B \b.
// It records the pair of relevant characters and does not
// determine the implied flags until absolutely necessary
// (most of the time, that means never).
type LazyFlag = uint64

function new_lazy_flag(r1: character, r2: character) -> LazyFlag {
    return (((r1 as uint64) << 32) | (r2 as uint32 as uint64)) as LazyFlag
}

function (f: LazyFlag).match(mutable op: syntax::EmptyOp) -> boolean {
    if op == 0 {
        return true
    }
    let r1 = (f >> 32) as character
    if op & syntax::EMPTY_BEGIN_LINE != 0 {
        if r1 != '\n' and r1 >= 0 {
            return false
        }
        op &= ~(syntax::EMPTY_BEGIN_LINE as syntax::EmptyOp)
    }
    if op & syntax::EMPTY_BEGIN_TEXT != 0 {
        if r1 >= 0 {
            return false
        }
        op &= ~(syntax::EMPTY_BEGIN_TEXT as syntax::EmptyOp)
    }
    if op == 0 {
        return true
    }
    let r2 = f as character
    if op & syntax::EMPTY_END_LINE != 0 {
        if r2 != '\n' and r2 >= 0 {
            return false
        }
        op &= ~(syntax::EMPTY_END_LINE as syntax::EmptyOp)
    }
    if op & syntax::EMPTY_END_TEXT != 0 {
        if r2 >= 0 {
            return false
        }
        op &= ~(syntax::EMPTY_END_TEXT as syntax::EmptyOp)
    }
    if op == 0 {
        return true
    }
    if syntax::is_word_char(r1) != syntax::is_word_char(r2) {
        op &= ~(syntax::EMPTY_WORD_BOUNDARY as syntax::EmptyOp)
    } else {
        op &= ~(syntax::EMPTY_NO_WORD_BOUNDARY as syntax::EmptyOp)
    }
    return op == 0
}

// Machine.match runs the machine over the input starting at pos.
// It reports whether a match was found.
// If so, m.matchcap holds the submatch information.
function (mutable m: &Machine).match(i: Input, mutable pos: integer) -> boolean {
    let start_cond = m.re.cond
    if start_cond == ~(0 as syntax::EmptyOp) {
        return false
    }
    m.matched = false
    for i in 0..<m.matchcap.length() {
        m.matchcap[i] = -1
    }
    let mutable runq = &m.q0
    let mutable nextq = &m.q1
    let mutable r = END_OF_TEXT
    let mutable r1 = END_OF_TEXT
    let mutable width = 0
    let mutable width1 = 0
    (r, width) = i.step(pos)
    if r != END_OF_TEXT {
        (r1, width1) = i.step(pos + width)
    }
    let mutable flag: LazyFlag = 0
    if pos == 0 {
        flag = new_lazy_flag(-1, r)
    } else {
        flag = i.context(pos)
    }
    loop {
        if runq.dense.length() == 0 {
            if start_cond & syntax::EMPTY_BEGIN_TEXT != 0 and pos != 0 {
                break
            }
            if m.matched {
                break
            }
            if m.re.prefix.length() > 0 and r1 != m.re.prefix_rune and i.can_check_prefix() {
                let advance = i.index(m.re, pos)
                if advance < 0 {
                    break
                }
                pos += advance
                (r, width) = i.step(pos)
                (r1, width1) = i.step(pos + width)
            }
        }
        if not m.matched {
            if m.matchcap.length() > 0 {
                m.matchcap[0] = pos
            }
            m.add(runq, m.p.start as uint32, pos, m.matchcap, &flag, nil)
        }
        flag = new_lazy_flag(r, r1)
        m.step(runq, nextq, pos, pos + width, r, &flag)
        if width == 0 {
            break
        }
        if m.matchcap.length() == 0 and m.matched {
            break
        }
        pos += width
        (r, width) = (r1, width1)
        if r != END_OF_TEXT {
            (r1, width1) = i.step(pos + width)
        }
        (runq, nextq) = (nextq, runq)
    }
    m.clear(nextq)
    return m.matched
}

// Machine.clear frees all threads on the thread queue.
function (mutable m: &Machine).clear(mutable q: &Queue) {
    for d in q.dense {
        if d.t != nil {
            m.pool = m.pool.appending(d.t)
        }
    }
    q.dense = q.dense[..<0]
}

// Machine.step executes one step of the machine, running each of the threads
// on runq and appending new threads to nextq.
// The step processes the character c (which may be endOfText),
// which starts at position pos and ends at nextPos.
// nextCond gives the setting for the empty-width flags after c.
function (mutable m: &Machine).step(mutable runq: &Queue, nextq: &Queue, pos: integer, next_pos: integer, c: character, next_cond: &LazyFlag) {
    let longest = m.re.longest_field
    {
        let mutable j = 0
        while j < runq.dense.length() {
            let d = &runq.dense[j]
            let mutable t = d.t
            if t == nil {
                j += 1
                continue
            }
            if longest and m.matched and t.cap.length() > 0 and m.matchcap[0] < t.cap[0] {
                m.pool = m.pool.appending(t)
                j += 1
                continue
            }
            let mutable i = t.inst
            let mutable add = false
            when i.op is {
                syntax::INST_MATCH => {
                    if t.cap.length() > 0 and (not longest or not m.matched or m.matchcap[1] < pos) {
                        t.cap[1] = pos
                        m.matchcap.copy_from(t.cap)
                    }
                    if not longest {
                        for d in runq.dense[j + 1..] {
                            if d.t != nil {
                                m.pool = m.pool.appending(d.t)
                            }
                        }
                        runq.dense = runq.dense[..<0]
                    }
                    m.matched = true
                }
                syntax::INST_RUNE => {
                    add = i.match_rune(c)
                }
                syntax::INST_RUNE1 => {
                    add = c == i.rune[0]
                }
                syntax::INST_RUNE_ANY => {
                    add = true
                }
                syntax::INST_RUNE_ANY_NOT_NL => {
                    add = c != '\n'
                }
                _ => {
                    panic("bad inst")
                }
            }
            if add {
                t = m.add(nextq, i.out, next_pos, t.cap, next_cond, t)
            }
            if t != nil {
                m.pool = m.pool.appending(t)
            }
            j += 1
        }
    }
    runq.dense = runq.dense[..<0]
}

// Machine.add adds an entry to q for pc, unless the q already has such an entry.
// It also recursively adds an entry for all instructions reachable from pc by following
// empty-width conditions satisfied by cond.  pos gives the current position
// in the input.
function (mutable m: &Machine).add(mutable q: &Queue, mutable pc: uint32, pos: integer, mutable cap: [integer], cond: &LazyFlag, mutable t: &Thread) -> &Thread {
    label 'again:
    if pc == 0 {
        return t
    }
    {
        let j = q.sparse[pc]
        if j < q.dense.length() as uint32 and q.dense[j].pc == pc {
            return t
        }
    }
    let j = q.dense.length()
    q.dense = q.dense[..<j + 1]
    let mutable d = &q.dense[j]
    d.t = nil
    d.pc = pc
    q.sparse[pc] = j as uint32
    let i = &m.p.inst[pc]
    when i.op is {
        syntax::INST_FAIL => {
        }
        syntax::INST_ALT | syntax::INST_ALT_MATCH => {
            t = m.add(q, i.out, pos, cap, cond, t)
            pc = i.arg
            jump 'again
        }
        syntax::INST_EMPTY_WIDTH => {
            if cond.match(i.arg as syntax::EmptyOp) {
                pc = i.out
                jump 'again
            }
        }
        syntax::INST_NOP => {
            pc = i.out
            jump 'again
        }
        syntax::INST_CAPTURE => {
            if i.arg as integer < cap.length() {
                let opos = cap[i.arg]
                cap[i.arg] = pos
                m.add(q, i.out, pos, cap, cond, nil)
                cap[i.arg] = opos
            } else {
                pc = i.out
                jump 'again
            }
        }
        syntax::INST_MATCH | syntax::INST_RUNE | syntax::INST_RUNE1 | syntax::INST_RUNE_ANY | syntax::INST_RUNE_ANY_NOT_NL => {
            if t == nil {
                t = m.alloc(i)
            } else {
                t.inst = i
            }
            if cap.length() > 0 and &t.cap[0] != &cap[0] {
                t.cap.copy_from(cap)
            }
            d.t = t
            t = nil
        }
        _ => {
            panic("unhandled")
        }
    }
    return t
}

struct OnePassMachine {
    inputs: Inputs,
    matchcap: [integer],
}

let mutable one_pass_pool = sync::Pool {}

function new_one_pass_machine() -> &OnePassMachine {
    let (mutable m, ok) = try_as<&OnePassMachine>(one_pass_pool.get())
    if not ok {
        m = &OnePassMachine {}
    }
    return m
}

function free_one_pass_machine(mutable m: &OnePassMachine) {
    m.inputs.clear()
    one_pass_pool.put(m)
}

// Regexp.do_one_pass implements r.find using the one-pass execution engine.
function (mutable re: &Regexp).do_one_pass(ir: io::RuneReader, ib: [byte], is: string, mutable pos: integer, ncap: integer, mutable dst_cap: [integer]) -> [integer] {
    let start_cond = re.cond
    if start_cond == ~(0 as syntax::EmptyOp) {
        return nil
    }
    let mutable m = new_one_pass_machine()
    if m.matchcap.capacity() < ncap {
        m.matchcap = ([integer])::with_length(ncap)
    } else {
        m.matchcap = m.matchcap[..<ncap]
    }
    let mutable matched = false
    for i in 0..<m.matchcap.length() {
        m.matchcap[i] = -1
    }
    let (i, _) = m.inputs.init(ir, ib, is)
    let mutable r = END_OF_TEXT
    let mutable r1 = END_OF_TEXT
    let mutable width = 0
    let mutable width1 = 0
    (r, width) = i.step(pos)
    if r != END_OF_TEXT {
        (r1, width1) = i.step(pos + width)
    }
    let mutable flag: LazyFlag = 0
    if pos == 0 {
        flag = new_lazy_flag(-1, r)
    } else {
        flag = i.context(pos)
    }
    let mutable pc = re.onepass.start
    let mutable inst = &re.onepass.inst[pc]
    if pos == 0 and flag.match(inst.inst.arg as syntax::EmptyOp) and re.prefix.length() > 0 and i.can_check_prefix() {
        if not i.has_prefix(re) {
            jump 'return
        }
        pos += re.prefix.length()
        (r, width) = i.step(pos)
        (r1, width1) = i.step(pos + width)
        flag = i.context(pos)
        pc = re.prefix_end as integer
    }
    loop {
        inst = &re.onepass.inst[pc]
        pc = inst.inst.out as integer
        when inst.inst.op is {
            syntax::INST_MATCH => {
                matched = true
                if m.matchcap.length() > 0 {
                    m.matchcap[0] = 0
                    m.matchcap[1] = pos
                }
                jump 'return
            }
            syntax::INST_RUNE => {
                if not inst.inst.match_rune(r) {
                    jump 'return
                }
            }
            syntax::INST_RUNE1 => {
                if r != inst.inst.rune[0] {
                    jump 'return
                }
            }
            syntax::INST_RUNE_ANY => {
            }
            syntax::INST_RUNE_ANY_NOT_NL => {
                if r == '\n' {
                    jump 'return
                }
            }
            syntax::INST_ALT | syntax::INST_ALT_MATCH => {
                pc = one_pass_next(inst, r) as integer
                continue
            }
            syntax::INST_FAIL => {
                jump 'return
            }
            syntax::INST_NOP => {
                continue
            }
            syntax::INST_EMPTY_WIDTH => {
                if not flag.match(inst.inst.arg as syntax::EmptyOp) {
                    jump 'return
                }
                continue
            }
            syntax::INST_CAPTURE => {
                if inst.inst.arg as integer < m.matchcap.length() {
                    m.matchcap[inst.inst.arg] = pos
                }
                continue
            }
            _ => {
                panic("bad inst")
            }
        }
        if width == 0 {
            break
        }
        flag = new_lazy_flag(r, r1)
        pos += width
        (r, width) = (r1, width1)
        if r != END_OF_TEXT {
            (r1, width1) = i.step(pos + width)
        }
    }
    label 'return:
    if not matched {
        free_one_pass_machine(m)
        return nil
    }
    dst_cap = dst_cap.extend(m.matchcap)
    free_one_pass_machine(m)
    return dst_cap
}

// Regexp.do_match reports whether either r, b or s match the regexp.
function (mutable re: &Regexp).do_match(r: io::RuneReader, b: [byte], s: string) -> boolean {
    return re.find_inner(r, b, s, 0, 0, nil) != nil
}

// Regexp.find_inner finds the leftmost match in the input, appends the position
// of its subexpressions to dstCap and returns dstCap.
// nil is returned if no matches are found and non-nil if matches are found.
function (mutable re: &Regexp).find_inner(r: io::RuneReader, b: [byte], s: string, pos: integer, ncap: integer, mutable dst_cap: [integer]) -> [integer] {
    if dst_cap == nil {
        dst_cap = array_no_ints[..<0].clip()
    }
    if r == nil and b.length() + s.length() < re.min_input_len {
        return nil
    }
    if re.onepass != nil {
        return re.do_one_pass(r, b, s, pos, ncap, dst_cap)
    }
    if r == nil and b.length() + s.length() < re.max_bit_state_len {
        return re.backtrack(b, s, pos, ncap, dst_cap)
    }
    let mutable m = re.get()
    let (i, _) = m.inputs.init(r, b, s)
    m.init(ncap)
    if not m.match(i, pos) {
        re.put(m)
        return nil
    }
    dst_cap = dst_cap.extend(m.matchcap)
    re.put(m)
    return dst_cap
}

// array_no_ints is returned by find match if nil dstCap is passed
// to it with ncap=0.
let mutable array_no_ints: [integer; 0] = ([integer; 0])::zero()

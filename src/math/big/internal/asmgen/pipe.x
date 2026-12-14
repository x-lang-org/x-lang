// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/pipe.go
module asmgen

import fmt
import math.bits
import slices

// A Pipe manages the input and output data pipelines for a function's
// memory operations.
// The input is one or more equal-length slices of words, so collectively
// it can be viewed as a matrix, in which each slice is a row and each column
// is a set of corresponding words from the different slices.
// The output can be viewed the same way, although it is often just one row.
export struct Pipe {
    f: &Func,
    label: string,
    backward: boolean,
    started: boolean,
    loaded: boolean,
    in_ptr: [RegPtr],
    hints: [Hint],
    out_ptr: [RegPtr],
    index: Reg,
    use_index_counter: boolean,
    index_counter: integer,
    read_off: integer,
    write_off: integer,
    factors: [integer],
    counts: [Reg],
    need_write: boolean,
    max_columns: integer,
    unroll_start: () -> unit,
    unroll_end: () -> unit,
}

// Func.pipe creates and returns a new pipe for use in the function f.
export function (f: &Func).pipe() -> &Pipe {
    let a = f.asm
    let mutable p = &Pipe { f: f, label: "loop", max_columns: 10000000 }
    {
        let m = a.arch.max_columns
        if m != 0 {
            p.max_columns = m
        }
    }
    return p
}

// Pipe.set_backward sets the pipe to process the input and output columns in reverse order.
// This is needed for left shifts, which might otherwise overwrite data they will read later.
export function (mutable p: &Pipe).set_backward() {
    if p.loaded {
        p.f.asm.fatalf("SetBackward after Start/LoadPtrs")
    }
    p.backward = true
}

// Pipe.set_use_index_counter sets the pipe to use an index counter if possible,
// meaning the loop counter is also used as an index for accessing the slice data.
// This clever trick is slower on modern processors, but it is still necessary on 386.
// On non-386 systems, SetUseIndexCounter is a no-op.
export function (mutable p: &Pipe).set_use_index_counter() {
    if p.f.asm.arch.mem_index == nil {
        return
    }
    p.use_index_counter = true
}

// Pipe.set_label sets the label prefix for the loops emitted by the pipe.
// The default prefix is "loop".
export function (mutable p: &Pipe).set_label(label: string) {
    p.label = label
}

// Pipe.set_max_columns sets the maximum number of
// columns processed in a single loop body call.
export function (mutable p: &Pipe).set_max_columns(m: integer) {
    p.max_columns = m
}

// Pipe.set_hint records that the inputs from the named vector
// should be allocated with the given register hint.
// If the hint indicates a single register on the target architecture,
// then SetHint calls SetMaxColumns(1), since the hinted register
// can only be used for one value at a time.
export function (mutable p: &Pipe).set_hint(name: string, hint: Hint) {
    if hint == HINT_MEM_OK and not p.f.asm.arch.mem_ok {
        return
    }
    let i = slices::index(p.f.inputs, name)
    if i < 0 {
        p.f.asm.fatalf("unknown input name %s", name)
    }
    if p.f.asm.hint(hint) != "" {
        p.set_max_columns(1)
    }
    while p.hints.length() <= i {
        p.hints = p.hints.appending(HINT_NONE)
    }
    p.hints[i] = hint
}

// Pipe.load_ptrs loads the slice pointer arguments into registers,
// assuming that the slice length n has already been loaded
// into the register n.
// Start will call LoadPtrs if it has not been called already.
// LoadPtrs only needs to be called explicitly when code needs
// to use LoadN before Start, like when the shift.go generators
// read an initial word before the loop.
export function (mutable p: &Pipe).load_ptrs(n: Reg) {
    let mutable a = p.f.asm
    if p.loaded {
        a.fatalf("pointers already loaded")
    }
    p.loaded = true
    for name in p.f.inputs {
        p.in_ptr = p.in_ptr.appending(p.f.arg(name + "_base") as RegPtr)
    }
    for name in p.f.outputs {
        p.out_ptr = p.out_ptr.appending(p.f.arg(name + "_base") as RegPtr)
    }
    when {
        p.backward and p.use_index_counter => {
            a.comment("run loop backward, using counter as positive index")
            p.index_counter = +1
            p.index = n
        }
        not p.backward and p.use_index_counter => {
            a.comment("use counter as negative index")
            p.index_counter = -1
            p.index = n
            for ptr in p.in_ptr {
                a.add_words(n, ptr, ptr)
            }
            for ptr in p.out_ptr {
                a.add_words(n, ptr, ptr)
            }
            a.neg(n, n)
        }
        p.backward => {
            a.comment("run loop backward")
            for ptr in p.in_ptr {
                a.add_words(n, ptr, ptr)
            }
            for ptr in p.out_ptr {
                a.add_words(n, ptr, ptr)
            }
        }
        not p.backward => {
        }
    }
}

// Pipe.load_n returns the next n columns of input words as a slice of rows.
// Regs for inputs that have been marked using p.SetMemOK will be direct memory references.
// Regs for other inputs will be newly allocated registers and must be freed.
export function (mutable p: &Pipe).load_n(n: integer) -> [[Reg]] {
    let mutable a = p.f.asm
    let mutable regs = ([[Reg]])::with_length(p.in_ptr.length())
    for (i, ptr) in p.in_ptr {
        regs[i] = ([Reg])::with_length(n)
        when {
            a.arch.load_inc_n != nil => {
                for j in 0..<regs[i].length() {
                    regs[i][j] = p.f.asm.reg()
                }
                if p.backward {
                    a.arch.load_dec_n(a, ptr, regs[i])
                } else {
                    a.arch.load_inc_n(a, ptr, regs[i])
                }
            }
            _ => {
                for j in 0..<n {
                    let mutable off = p.read_off + j
                    if p.backward {
                        off = -(off + 1)
                    }
                    let mutable mem = Reg {}
                    if p.index_counter != 0 {
                        mem = a.arch.mem_index(a, off * a.arch.word_bytes, p.index, ptr)
                    } else {
                        mem = ptr.mem(off * a.arch.word_bytes)
                    }
                    let mutable h = HINT_NONE
                    if i < p.hints.length() {
                        h = p.hints[i]
                    }
                    if h == HINT_MEM_OK {
                        regs[i][j] = mem
                    } else {
                        let r = p.f.asm.reg_hint(h)
                        a.mov(mem, r)
                        regs[i][j] = r
                    }
                }
            }
        }
    }
    p.read_off += n
    return regs
}

// Pipe.store_n writes regs (a slice of rows) to the next n columns of output, where n = len(regs[0]).
export function (mutable p: &Pipe).store_n(regs: [[Reg]]) {
    p.need_write = false
    let mutable a = p.f.asm
    if regs.length() != p.out_ptr.length() {
        p.f.asm.fatalf("wrong number of output rows")
    }
    let n = regs[0].length()
    for (i, ptr) in p.out_ptr {
        when {
            a.arch.store_inc_n != nil => {
                if p.backward {
                    a.arch.store_dec_n(a, ptr, regs[i])
                } else {
                    a.arch.store_inc_n(a, ptr, regs[i])
                }
            }
            _ => {
                for (j, r) in regs[i] {
                    let mutable off = p.write_off + j
                    if p.backward {
                        off = -(off + 1)
                    }
                    let mutable mem = Reg {}
                    if p.index_counter != 0 {
                        mem = a.arch.mem_index(a, off * a.arch.word_bytes, p.index, ptr)
                    } else {
                        mem = ptr.mem(off * a.arch.word_bytes)
                    }
                    a.mov(r, mem)
                }
            }
        }
    }
    p.write_off += n
}

// Pipe.advance_ptrs advances the pointers by step
// or handles bookkeeping for an imminent index advance by step
// that the caller will do.
function (mutable p: &Pipe).advance_ptrs(mutable step: integer) {
    let mutable a = p.f.asm
    when {
        a.arch.load_inc_n != nil => {
        }
        _ => {
            p.read_off -= step
            p.write_off -= step
            if p.index_counter == 0 {
                if p.backward {
                    step = -step
                }
                for ptr in p.in_ptr {
                    a.add(a.imm(step * a.arch.word_bytes), ptr as Reg, ptr as Reg, KEEP_CARRY)
                }
                for ptr in p.out_ptr {
                    a.add(a.imm(step * a.arch.word_bytes), ptr as Reg, ptr as Reg, KEEP_CARRY)
                }
            }
        }
    }
}

// Pipe.drop_input deletes the named input from the pipe,
// usually because it has been exhausted.
// (This is not used yet but will be used in a future generator.)
export function (mutable p: &Pipe).drop_input(name: string) {
    let i = slices::index(p.f.inputs, name)
    if i < 0 {
        p.f.asm.fatalf("unknown input %s", name)
    }
    let ptr = p.in_ptr[i]
    p.f.asm.free(ptr as Reg)
    p.in_ptr = slices::delete(p.in_ptr, i, i + 1)
    p.f.inputs = slices::delete(p.f.inputs, i, i + 1)
    if p.hints.length() > i {
        p.hints = slices::delete(p.hints, i, i + 1)
    }
}

// Pipe.start prepares to loop over n columns.
// The factors give a sequence of unrolling factors to use,
// which must be either strictly increasing or strictly decreasing
// and must include 1.
// For example, 4, 1 means to process 4 elements at a time
// and then 1 at a time for the final 0-3; specifying 1,4 instead
// handles 0-3 elements first and then 4 at a time.
// Similarly, 32, 4, 1 means to process 32 at a time,
// then 4 at a time, then 1 at a time.
// One benefit of using 1, 4 instead of 4, 1 is that the body
// processing 4 at a time needs more registers, and if it is
// the final body, the register holding the fragment count (0-3)
// has been freed and is available for use.
// Start may modify the carry flag.
// Start must be followed by a call to Loop1 or LoopN,
// but it is permitted to emit other instructions first,
// for example to set an initial carry flag.
export function (mutable p: &Pipe).start(n: Reg, factors: [integer]...) {
    let mutable a = p.f.asm
    if p.started {
        a.fatalf("loop already started")
    }
    if p.use_index_counter and factors.length() > 1 {
        a.fatalf("cannot call SetUseIndexCounter and then use Start with factors != [1]; have factors = %v", factors)
    }
    p.started = true
    if not p.loaded {
        if factors.length() == 1 {
            p.set_use_index_counter()
        }
        p.load_ptrs(n)
    }
    {
        let off = p.read_off
        if off != 0 {
            if p.index_counter < 0 {
                a.add(a.imm(off), n, n, SMASH_CARRY)
            } else {
                a.sub(a.imm(off), n, n, SMASH_CARRY)
            }
            if p.index_counter != 0 {
                p.read_off -= off
                p.write_off -= off
            }
        }
    }
    p.restart(n, factors...)
}

// Pipe.restart prepares to loop over an additional n columns,
// beyond a previous loop run by p.Start/p.Loop.
export function (mutable p: &Pipe).restart(n: Reg, mutable factors: [integer]...) {
    let mutable a = p.f.asm
    if not p.started {
        a.fatalf("pipe not started")
    }
    p.factors = factors
    p.counts = ([Reg])::with_length(factors.length())
    if factors.length() == 0 {
        factors = [1]
    }
    if factors.length() > 1 {
        a.comment("compute unrolled loop lengths")
    }
    when {
        factors[0] == 1 => {
            let mutable div = 1
            for (i, f) in factors[1..] {
                if f <= factors[i] {
                    a.fatalf("non-increasing factors %v", factors)
                }
                if f & (f - 1) != 0 {
                    a.fatalf("non-power-of-two factors %v", factors)
                }
                let t = p.f.asm.reg()
                f /= div
                a.and(a.imm(f - 1), n, t)
                a.rsh(a.imm(bits::trailing_zeros(f as uint)), n, n)
                div *= f
                p.counts[i] = t
            }
            p.counts[p.counts.length() - 1] = n
        }
        factors[factors.length() - 1] == 1 => {
            for (i, f) in factors[..<factors.length() - 1] {
                if f <= factors[i + 1] {
                    a.fatalf("non-decreasing factors %v", factors)
                }
                if f & (f - 1) != 0 {
                    a.fatalf("non-power-of-two factors %v", factors)
                }
                let t = p.f.asm.reg()
                a.rsh(a.imm(bits::trailing_zeros(f as uint)), n, t)
                a.and(a.imm(f - 1), n, n)
                p.counts[i] = t
            }
            p.counts[p.counts.length() - 1] = n
        }
        _ => {
            a.fatalf("invalid factors %v", factors)
        }
    }
}

// Pipe.done frees all the registers allocated by the pipe.
export function (mutable p: &Pipe).done() {
    for ptr in p.in_ptr {
        p.f.asm.free(ptr as Reg)
    }
    p.in_ptr = nil
    for ptr in p.out_ptr {
        p.f.asm.free(ptr as Reg)
    }
    p.out_ptr = nil
    p.index = Reg {}
}

// Pipe.loop emits code for the loop, calling block repeatedly to emit code that
// handles a block of N input columns (for arbitrary N = len(in[0]) chosen by p).
// block must call p.StoreN(out) to write N output columns.
// The out slice is a pre-allocated matrix of uninitialized Reg values.
// block is expected to set each entry to the Reg that should be written
// before calling p.StoreN(out).
// For example, if the loop is to be unrolled 4x in blocks of 2 columns each,
// the sequence of calls to emit the unrolled loop body is:
// start()  // set by pAtUnrollStart
// ... reads for 2 columns ...
// block()
// ... writes for 2 columns ...
// ... reads for 2 columns ...
// block()
// ... writes for 2 columns ...
// end()  // set by p.AtUnrollEnd
// Any registers allocated during block are freed automatically when block returns.
export function (mutable p: &Pipe).loop(block: ([[Reg]], [[Reg]]) -> unit) {
    if p.factors == nil {
        p.f.asm.fatalf("Pipe.Start not called")
    }
    for (i, factor) in p.factors {
        let n = p.counts[i]
        p.unroll(n, factor, block)
        if i < p.factors.length() - 1 {
            p.f.asm.free(n)
        }
    }
    p.factors = nil
}

// Pipe.at_unroll_start sets a function to call at the start of an unrolled sequence.
// See `Pipe.loop` for details.
export function (mutable p: &Pipe).at_unroll_start(start: () -> unit) {
    p.unroll_start = start
}

// Pipe.at_unroll_end sets a function to call at the end of an unrolled sequence.
// See `Pipe.loop` for details.
export function (mutable p: &Pipe).at_unroll_end(end: () -> unit) {
    p.unroll_end = end
}

// Pipe.unroll emits a single unrolled loop for the given factor, iterating n times.
function (mutable p: &Pipe).unroll(n: Reg, factor: integer, block: ([[Reg]], [[Reg]]) -> unit) {
    let mutable a = p.f.asm
    let label = fmt::sprintf("%s%d", p.label, factor)
    a.label(label)
    if a.arch.loop_top != "" {
        a.printf("\t" + a.arch.loop_top + "\n", n, label + "done")
    } else {
        a.jmp_zero(n, label + "done")
    }
    a.label(label + "cont")
    if factor < p.max_columns {
        a.comment("unroll %dX", factor)
    } else {
        a.comment("unroll %dX in batches of %d", factor, p.max_columns)
    }
    if p.unroll_start != nil {
        p.unroll_start()
    }
    {
        let mutable done = 0
        while done < factor {
            let batch = min(factor - done, p.max_columns)
            let regs = a.regs_used()
            let mutable out = ([[Reg]])::with_length(p.out_ptr.length())
            for i in 0..<out.length() {
                out[i] = ([Reg])::with_length(batch)
            }
            let in = p.load_n(batch)
            p.need_write = true
            block(in, out)
            if p.need_write and p.out_ptr.length() > 0 {
                a.fatalf("missing p.Write1 or p.StoreN")
            }
            a.set_regs_used(regs)
            done += batch
        }
    }
    if p.unroll_end != nil {
        p.unroll_end()
    }
    p.advance_ptrs(factor)
    when {
        p.index_counter >= 0 and a.arch.loop_bottom != "" => {
            a.printf("\t" + a.arch.loop_bottom + "\n", n, label + "cont")
        }
        p.index_counter >= 0 => {
            a.sub(a.imm(1), n, n, KEEP_CARRY)
            a.jmp_non_zero(n, label + "cont")
        }
        p.index_counter < 0 and a.arch.loop_bottom_neg != "" => {
            a.printf("\t" + a.arch.loop_bottom_neg + "\n", n, label + "cont")
        }
        p.index_counter < 0 => {
            a.add(a.imm(1), n, n, KEEP_CARRY)
        }
    }
    a.label(label + "done")
}

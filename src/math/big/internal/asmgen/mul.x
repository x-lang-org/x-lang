// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/mul.go
module asmgen

// mul_add_vww generates mulAddVWW, which does z, c = x*m + a.
function mul_add_vww(mutable a: &Asm) {
    let f = a.func("func mulAddVWW(z, x []Word, m, a Word) (c Word)")
    if a.alt_carry().valid() {
        add_mul_virtual_carry(f, 0)
        return
    }
    add_mul(f, "", "x", 0)
}

// add_mul_vvww generates addMulVVWW which does z, c = x + y*m + a.
// (A more pedantic name would be addMulAddVVWW.)
function add_mul_vvww(mutable a: &Asm) {
    let f = a.func("func addMulVVWW(z, x, y []Word, m, a Word) (c Word)")
    if a.alt_carry().valid() {
        add_mul_virtual_carry(f, 1)
        return
    }
    if a.jmp_enable(OPTION_ALT_CARRY, "altcarry") {
        let regs = a.regs_used()
        add_mul(f, "x", "y", 1)
        a.label("altcarry")
        a.set_option(OPTION_ALT_CARRY, true)
        a.set_regs_used(regs)
        add_mul_alt(f)
        a.set_option(OPTION_ALT_CARRY, false)
        return
    }
    add_mul(f, "x", "y", 1)
}

// Computing z = addsrc + m*mulsrc + a, we need:
// for i := range z {
// lo, hi := m * mulsrc[i]
// lo, carry = bits.Add(lo, a, 0)
// lo, carryAlt = bits.Add(lo, addsrc[i], 0)
// z[i] = lo
// a = hi + carry + carryAlt  // cannot overflow
// }
// The final addition cannot overflow because after processing N words,
// the maximum possible value is (for a 64-bit system):
// (2**64N - 1) + (2**64 - 1)*(2**64N - 1) + (2**64 - 1)
// = (2**64)*(2**64N - 1) + (2**64 - 1)
// = 2**64(N+1) - 1,
// which fits in N+1 words (the high order one being the new value of a).
// (For example, with 3 decimal words, 999 + 9*999 + 9 = 999*10 + 9 = 9999.)
// If we unroll the loop a bit, then we can chain the carries in two passes.
// Consider:
// lo0, hi0 := m * mulsrc[i]
// lo0, carry = bits.Add(lo0, a, 0)
// lo0, carryAlt = bits.Add(lo0, addsrc[i], 0)
// z[i] = lo0
// a = hi + carry + carryAlt // cannot overflow
// lo1, hi1 := m * mulsrc[i]
// lo1, carry = bits.Add(lo1, a, 0)
// lo1, carryAlt = bits.Add(lo1, addsrc[i], 0)
// z[i] = lo1
// a = hi + carry + carryAlt // cannot overflow
// lo2, hi2 := m * mulsrc[i]
// lo2, carry = bits.Add(lo2, a, 0)
// lo2, carryAlt = bits.Add(lo2, addsrc[i], 0)
// z[i] = lo2
// a = hi + carry + carryAlt // cannot overflow
// lo3, hi3 := m * mulsrc[i]
// lo3, carry = bits.Add(lo3, a, 0)
// lo3, carryAlt = bits.Add(lo3, addsrc[i], 0)
// z[i] = lo3
// a = hi + carry + carryAlt // cannot overflow
// There are three ways we can optimize this sequence.
// (1) Reordering, we can chain carries so that we can use one hardware carry flag
// but amortize the cost of saving and restoring it across multiple instructions:
// // multiply
// lo0, hi0 := m * mulsrc[i]
// lo1, hi1 := m * mulsrc[i+1]
// lo2, hi2 := m * mulsrc[i+2]
// lo3, hi3 := m * mulsrc[i+3]
// lo0, carry = bits.Add(lo0, a, 0)
// lo1, carry = bits.Add(lo1, hi0, carry)
// lo2, carry = bits.Add(lo2, hi1, carry)
// lo3, carry = bits.Add(lo3, hi2, carry)
// a = hi3 + carry // cannot overflow
// // add
// lo0, carryAlt = bits.Add(lo0, addsrc[i], 0)
// lo1, carryAlt = bits.Add(lo1, addsrc[i+1], carryAlt)
// lo2, carryAlt = bits.Add(lo2, addsrc[i+2], carryAlt)
// lo3, carryAlt = bits.Add(lo3, addrsc[i+3], carryAlt)
// a = a + carryAlt // cannot overflow
// z[i] = lo0
// z[i+1] = lo1
// z[i+2] = lo2
// z[i+3] = lo3
// addMul takes this approach, using the hardware carry flag
// first for carry and then for carryAlt.
// (2) addMulAlt assumes there are two hardware carry flags available.
// It dedicates one each to carry and carryAlt, so that a multi-block
// unrolling can keep the flags in hardware across all the blocks.
// So even if the block size is 1, the code can do:
// // multiply and add
// lo0, hi0 := m * mulsrc[i]
// lo0, carry = bits.Add(lo0, a, 0)
// lo0, carryAlt = bits.Add(lo0, addsrc[i], 0)
// z[i] = lo0
// lo1, hi1 := m * mulsrc[i+1]
// lo1, carry = bits.Add(lo1, hi0, carry)
// lo1, carryAlt = bits.Add(lo1, addsrc[i+1], carryAlt)
// z[i+1] = lo1
// lo2, hi2 := m * mulsrc[i+2]
// lo2, carry = bits.Add(lo2, hi1, carry)
// lo2, carryAlt = bits.Add(lo2, addsrc[i+2], carryAlt)
// z[i+2] = lo2
// lo3, hi3 := m * mulsrc[i+3]
// lo3, carry = bits.Add(lo3, hi2, carry)
// lo3, carryAlt = bits.Add(lo3, addrsc[i+3], carryAlt)
// z[i+3] = lo2
// a = hi3 + carry + carryAlt // cannot overflow
// (3) addMulVirtualCarry optimizes for systems with explicitly computed carry bits
// (loong64, mips, riscv64), cutting the number of actual instructions almost by half.
// Look again at the original word-at-a-time version:
// lo1, hi1 := m * mulsrc[i]
// lo1, carry = bits.Add(lo1, a, 0)
// lo1, carryAlt = bits.Add(lo1, addsrc[i], 0)
// z[i] = lo1
// a = hi + carry + carryAlt // cannot overflow
// Although it uses four adds per word, those are cheap adds: the two bits.Add adds
// use two instructions each (ADD+SLTU) and the final + adds only use one ADD each,
// for a total of 6 instructions per word. In contrast, the middle stanzas in (2) use
// only two “adds” per word, but these are SetCarry|UseCarry adds, which compile to
// five instruction each, for a total of 10 instructions per word. So the word-at-a-time
// loop is actually better. And we can reorder things slightly to use only a single carry bit:
// lo1, hi1 := m * mulsrc[i]
// lo1, carry = bits.Add(lo1, a, 0)
// a = hi + carry
// lo1, carry = bits.Add(lo1, addsrc[i], 0)
// a = a + carry
// z[i] = lo1
function add_mul(mutable f: &Func, addsrc: string, mulsrc: string, mul_index: integer) {
    let mutable a = f.asm
    let mutable mh = HINT_NONE
    if a.arch == arch386 and addsrc != "" {
        mh = HINT_MEM_OK
    }
    let m = f.arg_hint("m", mh)
    let c = f.arg("a")
    let n = f.arg("z_len")
    let mutable p = f.pipe()
    if addsrc != "" {
        p.set_hint(addsrc, HINT_MEM_OK)
    }
    p.set_hint(mulsrc, HINT_MUL_SRC)
    let mutable unroll = [1, 4]
    when a.arch is {
        arch386 => {
            unroll = [1]
        }
        arch_arm => {
            p.set_max_columns(2)
        }
        arch_arm64 => {
            unroll = [1, 8]
        }
    }
    p.start(n, unroll...)
    p.loop(function(in: [[Reg]], mutable out: [[Reg]]) {
        a.comment("multiply")
        let mutable prev = c
        let mutable flag = SET_CARRY
        for (i, x) in in[mul_index] {
            let hi = a.reg_hint(HINT_MUL_HI)
            a.mul_wide(m, x, x, hi)
            a.add(prev, x, x, flag)
            flag = USE_CARRY | SET_CARRY
            if prev != c {
                a.free(prev)
            }
            out[0][i] = x
            prev = hi
        }
        a.add(a.imm(0), prev, c, USE_CARRY | SMASH_CARRY)
        if addsrc != "" {
            a.comment("add")
            let mutable flag = SET_CARRY
            for (i, x) in in[0] {
                a.add(x, out[0][i], out[0][i], flag)
                flag = USE_CARRY | SET_CARRY
            }
            a.add(a.imm(0), c, c, USE_CARRY | SMASH_CARRY)
        }
        p.store_n(out)
    })
    f.store_arg(c, "c")
    a.ret()
}

function add_mul_alt(mutable f: &Func) {
    let mutable a = f.asm
    let m = f.arg_hint("m", HINT_MUL_SRC)
    let c = f.arg("a")
    let n = f.arg("z_len")
    let mutable r0 = a.zr()
    if not r0.valid() {
        r0 = a.reg()
        a.mov(a.imm(0), r0)
    }
    let mutable p = f.pipe()
    p.set_label("alt")
    p.set_hint("x", HINT_MEM_OK)
    p.set_hint("y", HINT_MEM_OK)
    if a.arch == arch_amd64 {
        p.set_max_columns(2)
    }
    let mutable hi = Reg {}
    let mutable prev = c
    p.start(n, 1, 8)
    p.at_unroll_start(function() {
        a.comment("multiply and add")
        a.clear_carry(ADD_CARRY | ALT_CARRY)
        a.clear_carry(ADD_CARRY)
        hi = a.reg()
    })
    p.at_unroll_end(function() {
        a.add(r0, prev, c, USE_CARRY | SMASH_CARRY)
        a.add(r0, c, c, USE_CARRY | SMASH_CARRY | ALT_CARRY)
        prev = c
    })
    p.loop(function(in: [[Reg]], mutable out: [[Reg]]) {
        for (i, y) in in[1] {
            let x = in[0][i]
            let mutable lo = y
            if lo.is_mem() {
                lo = a.reg()
            }
            a.mul_wide(m, y, lo, hi)
            a.add(prev, lo, lo, USE_CARRY | SET_CARRY)
            a.add(x, lo, lo, USE_CARRY | SET_CARRY | ALT_CARRY)
            out[0][i] = lo
            (prev, hi) = (hi, prev)
        }
        p.store_n(out)
    })
    f.store_arg(c, "c")
    a.ret()
}

function add_mul_virtual_carry(mutable f: &Func, mul_index: integer) {
    let mutable a = f.asm
    let m = f.arg("m")
    let c = f.arg("a")
    let n = f.arg("z_len")
    let mutable p = f.pipe()
    p.start(n, 1, 4)
    p.loop(function(in: [[Reg]], mutable out: [[Reg]]) {
        a.comment("synthetic carry, one column at a time")
        let lo = a.reg()
        let hi = a.reg()
        for (i, x) in in[mul_index] {
            a.mul_wide(m, x, lo, hi)
            if mul_index == 1 {
                a.add(in[0][i], lo, lo, SET_CARRY)
                a.add(a.imm(0), hi, hi, USE_CARRY | SMASH_CARRY)
            }
            a.add(c, lo, x, SET_CARRY)
            a.add(a.imm(0), hi, c, USE_CARRY | SMASH_CARRY)
            out[0][i] = x
        }
        p.store_n(out)
    })
    f.store_arg(c, "c")
    a.ret()
}

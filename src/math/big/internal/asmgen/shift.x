// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/shift.go
module asmgen

// shift_vu generates lshVU and rshVU, which do
// z, c = x << s and z, c = x >> s, for 0 < s < _W.
function shift_vu(mutable a: &Asm, name: string) {
    let mutable f = a.func("func " + name + "(z, x []Word, s uint) (c Word)")
    let n = f.arg("z_len")
    a.jmp_zero(n, "ret0")
    let s = f.arg_hint("s", HINT_SHIFT_COUNT)
    let mutable p = f.pipe()
    if name == "lshVU" {
        p.set_backward()
    }
    let mutable unroll = [1, 4]
    if a.arch == arch386 {
        unroll = [1]
        p.set_use_index_counter()
    }
    p.load_ptrs(n)
    a.comment("shift first word into carry")
    let prev = p.load_n(1)[0][0]
    let mutable shift = a.lsh
    let mutable shift_wide = a.lsh_wide
    let mutable neg_shift = a.rsh
    let mutable neg_shift_reg = a.rsh_reg
    if name == "rshVU" {
        shift = a.rsh
        shift_wide = a.rsh_wide
        neg_shift = a.lsh
        neg_shift_reg = a.lsh_reg
    }
    if a.arch.has_shift_wide() {
        let c = a.reg()
        shift_wide(s, prev, a.imm(0), c)
        f.store_arg(c, "c")
        a.free(c)
        a.comment("shift remaining words")
        p.start(n, unroll...)
        p.loop(function(in: [[Reg]], mutable out: [[Reg]]) {
            let mutable old = prev
            for (i, x) in in[0] {
                shift_wide(s, x, old, old)
                out[0][i] = old
                old = x
            }
            p.store_n(out)
            a.mov(old, prev)
        })
        a.comment("store final shifted bits")
        shift(s, prev, prev)
    } else {
        let s_neg = a.reg()
        a.mov(a.imm(a.arch.word_bits), s_neg)
        a.sub(s, s_neg, s_neg, SMASH_CARRY)
        let c = a.reg()
        neg_shift(s_neg, prev, c)
        shift(s, prev, prev)
        f.store_arg(c, "c")
        a.free(c)
        a.comment("shift remaining words")
        p.start(n, unroll...)
        p.loop(function(in: [[Reg]], mutable out: [[Reg]]) {
            if a.has_reg_shift() {
                out[0] = out[0][..<1]
                for x in in[0] {
                    a.or(neg_shift_reg(s_neg, x), prev, prev)
                    out[0][0] = prev
                    p.store_n(out)
                    shift(s, x, prev)
                }
                return
            }
            let z0 = a.reg()
            let mutable z = z0
            for (i, x) in in[0] {
                neg_shift(s_neg, x, z)
                a.or(prev, z, z)
                shift(s, x, prev)
                out[0][i] = z
                z = x
            }
            p.store_n(out)
        })
        a.comment("store final shifted bits")
    }
    p.store_n([[prev]])
    p.done()
    a.free(s)
    a.ret()
    a.label("ret0")
    f.store_arg(a.imm(0), "c")
    a.ret()
}

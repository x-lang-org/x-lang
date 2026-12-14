// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/add.go
module asmgen

// add_or_sub_vv generates addVV or subVV,
// which do z, c = x ± y.
// The caller guarantees that z.length() == x.length() == y.length().
function add_or_sub_vv(mutable a: &Asm, name: string) {
    let mutable f = a.func("func " + name + "(z, x, y []Word) (c Word)")
    let mutable add = a.add
    let mutable which = ADD_CARRY
    if name == "subVV" {
        add = a.sub
        which = SUB_CARRY
    }
    let n = f.arg("z_len")
    let mutable p = f.pipe()
    p.set_hint("y", HINT_MEM_OK)
    p.start(n, 1, 4)
    let mutable c = Reg {}
    if not a.arch.carry_safe_loop {
        c = a.reg()
        a.mov(a.imm(0), c)
        a.eol("clear saved carry")
        p.at_unroll_start(function() {
            a.restore_carry(c)
            a.free(c)
        })
        p.at_unroll_end(function() {
            a.unfree(c)
            a.save_carry(c)
        })
    } else {
        a.clear_carry(which)
    }
    p.loop(function(in: [[Reg]], out: [[Reg]]) {
        for (i, x) in in[0] {
            let y = in[1][i]
            add(y, x, x, SET_CARRY | USE_CARRY)
        }
        p.store_n(in[..<1])
    })
    p.done()
    if c.valid() {
        a.convert_carry(which, c)
    } else {
        c = a.reg_hint(HINT_CARRY)
        a.save_convert_carry(which, c)
    }
    f.store_arg(c, "c")
    a.free(c)
    a.ret()
}

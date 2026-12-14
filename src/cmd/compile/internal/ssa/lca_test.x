// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/lca_test.go
module ssa

import testing
import unsafe as _

//go:linkname test_lc_agen cmd/compile/internal/ssa.testLCAgen
function test_lc_agen(mutable t: &testing::T, bg: BlockGen, size: integer) {
    let mutable c = test_config(t)
    let mutable fun = c.fun("entry", bg(size)...)
    check_func(fun.f)
    if size == 4 {
        t.log(fun.f.string())
    }
    let mutable lca1 = make_lc_arange(fun.f)
    let mutable lca2 = make_lc_aeasy(fun.f)
    for b in fun.f.blocks {
        for c in fun.f.blocks {
            let l1 = lca1.find(b, c)
            let l2 = lca2.find(b, c)
            if l1 != l2 {
                t.errorf("lca(%s,%s)=%s, want %s", b, c, l1, l2)
            }
        }
    }
}

//go:linkname test_lca_linear cmd/compile/internal/ssa.TestLCALinear
export function test_lca_linear(t: &testing::T) {
    test_lc_agen(t, gen_linear, 10)
    test_lc_agen(t, gen_linear, 100)
}

//go:linkname test_lca_fwd_back cmd/compile/internal/ssa.TestLCAFwdBack
export function test_lca_fwd_back(t: &testing::T) {
    test_lc_agen(t, gen_fwd_back, 10)
    test_lc_agen(t, gen_fwd_back, 100)
}

//go:linkname test_lca_many_pred cmd/compile/internal/ssa.TestLCAManyPred
export function test_lca_many_pred(t: &testing::T) {
    test_lc_agen(t, gen_many_pred, 10)
    test_lc_agen(t, gen_many_pred, 100)
}

//go:linkname test_lca_max_pred cmd/compile/internal/ssa.TestLCAMaxPred
export function test_lca_max_pred(t: &testing::T) {
    test_lc_agen(t, gen_max_pred, 10)
    test_lc_agen(t, gen_max_pred, 100)
}

//go:linkname test_lca_max_pred_value cmd/compile/internal/ssa.TestLCAMaxPredValue
export function test_lca_max_pred_value(t: &testing::T) {
    test_lc_agen(t, gen_max_pred_value, 10)
    test_lc_agen(t, gen_max_pred_value, 100)
}

// Simple implementation of LCA to compare against.
struct LcaEasy {
    parent: [&Block],
}

//go:linkname make_lc_aeasy cmd/compile/internal/ssa.makeLCAeasy
function make_lc_aeasy(f: &Func) -> &LcaEasy {
    return &LcaEasy { parent: dominators(f) }
}

function (mutable lca: &LcaEasy).find(mutable a: &Block, mutable b: &Block) -> &Block {
    let mutable da = lca.depth(a)
    let mutable db = lca.depth(b)
    while da > db {
        da -= 1
        a = lca.parent[a.id]
    }
    while da < db {
        db -= 1
        b = lca.parent[b.id]
    }
    while a != b {
        a = lca.parent[a.id]
        b = lca.parent[b.id]
    }
    return a
}

function (lca: &LcaEasy).depth(mutable b: &Block) -> integer {
    let mutable n = 0
    while b != nil {
        b = lca.parent[b.id]
        n += 1
    }
    return n
}

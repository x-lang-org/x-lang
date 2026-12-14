// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/fuse_test.go
module ssa

import cmd.compile.internal.types
import fmt
import strconv
import testing
import unsafe as _

//go:linkname test_fuse_eliminates_one_branch cmd/compile/internal/ssa.TestFuseEliminatesOneBranch
export function test_fuse_eliminates_one_branch(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("nilptr", OP_CONST_NIL, ptr_type, 0, nil), valu("bool1", OP_NEQ_PTR, c.config.types.bool, 0, nil, "ptr1", "nilptr"), if_cond("bool1", "then", "exit")), bloc("then", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    fuse_late(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["then"] and b.kind != BLOCK_INVALID {
            t.errorf("then was not eliminated, but should have")
        }
    }
}

//go:linkname test_fuse_eliminates_both_branches cmd/compile/internal/ssa.TestFuseEliminatesBothBranches
export function test_fuse_eliminates_both_branches(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("nilptr", OP_CONST_NIL, ptr_type, 0, nil), valu("bool1", OP_NEQ_PTR, c.config.types.bool, 0, nil, "ptr1", "nilptr"), if_cond("bool1", "then", "else")), bloc("then", goto("exit")), bloc("else", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    fuse_late(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["then"] and b.kind != BLOCK_INVALID {
            t.errorf("then was not eliminated, but should have")
        }
        if b == fun.blocks["else"] and b.kind != BLOCK_INVALID {
            t.errorf("else was not eliminated, but should have")
        }
    }
}

//go:linkname test_fuse_handles_phis cmd/compile/internal/ssa.TestFuseHandlesPhis
export function test_fuse_handles_phis(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("nilptr", OP_CONST_NIL, ptr_type, 0, nil), valu("bool1", OP_NEQ_PTR, c.config.types.bool, 0, nil, "ptr1", "nilptr"), if_cond("bool1", "then", "else")), bloc("then", goto("exit")), bloc("else", goto("exit")), bloc("exit", valu("phi", OP_PHI, ptr_type, 0, nil, "ptr1", "ptr1"), exit("mem")))
    check_func(fun.f)
    fuse_late(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["then"] and b.kind != BLOCK_INVALID {
            t.errorf("then was not eliminated, but should have")
        }
        if b == fun.blocks["else"] and b.kind != BLOCK_INVALID {
            t.errorf("else was not eliminated, but should have")
        }
    }
}

//go:linkname test_fuse_eliminates_empty_blocks cmd/compile/internal/ssa.TestFuseEliminatesEmptyBlocks
export function test_fuse_eliminates_empty_blocks(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let mutable fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("z0")), bloc("z1", goto("z2")), bloc("z3", goto("exit")), bloc("z2", goto("z3")), bloc("z0", goto("z1")), bloc("exit", exit("mem")))
    check_func(fun.f)
    fuse_late(fun.f)
    for (k, b) in fun.blocks {
        if k[..<1] == "z" and b.kind != BLOCK_INVALID {
            t.errorf("case1 %s was not eliminated, but should have", k)
        }
    }
    fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("c", OP_ARG, c.config.types.bool, 0, nil), if_cond("c", "z0", "z1")), bloc("z0", goto("exit")), bloc("z1", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    fuse_late(fun.f)
    for (k, b) in fun.blocks {
        if k[..<1] == "z" and b.kind != BLOCK_INVALID {
            t.errorf("case2 %s was not eliminated, but should have", k)
        }
    }
    fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("c1", OP_ARG, c.config.types.bool, 0, nil), if_cond("c1", "b0", "z0")), bloc("b0", valu("c2", OP_ARG, c.config.types.bool, 0, nil), if_cond("c2", "z1", "z0")), bloc("z0", goto("exit")), bloc("z1", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    fuse_late(fun.f)
    for (k, b) in fun.blocks {
        if k[..<1] == "z" and b.kind != BLOCK_INVALID {
            t.errorf("case3 %s was not eliminated, but should have", k)
        }
    }
}

//go:linkname test_fuse_side_effects cmd/compile/internal/ssa.TestFuseSideEffects
export function test_fuse_side_effects(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let mutable fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("b", OP_ARG, c.config.types.bool, 0, nil), if_cond("b", "then", "else")), bloc("then", valu("call1", OP_STATIC_CALL, types::type_mem, 0, aux_call_l_sym("_"), "mem"), goto("empty")), bloc("else", valu("call2", OP_STATIC_CALL, types::type_mem, 0, aux_call_l_sym("_"), "mem"), goto("empty")), bloc("empty", goto("loop")), bloc("loop", goto("loop")))
    check_func(fun.f)
    fuse_late(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["then"] and b.kind == BLOCK_INVALID {
            t.errorf("then is eliminated, but should not")
        }
        if b == fun.blocks["else"] and b.kind == BLOCK_INVALID {
            t.errorf("else is eliminated, but should not")
        }
    }
    fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("c1", OP_ARG, c.config.types.bool, 0, nil), valu("p", OP_ARG, c.config.types.int_ptr, 0, nil), if_cond("c1", "z0", "exit")), bloc("z0", valu("nilcheck", OP_NIL_CHECK, c.config.types.int_ptr, 0, nil, "p", "mem"), goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    fuse_late(fun.f)
    let (z0, ok) = fun.blocks["z0"]
    if not ok or z0.kind == BLOCK_INVALID {
        t.errorf("case2 z0 is eliminated, but should not")
    }
}

//go:linkname benchmark_fuse cmd/compile/internal/ssa.BenchmarkFuse
export function benchmark_fuse(mutable b: &testing::B) {
    for n in ([integer; 5]) { 1, 10, 100, 1000, 10000 } {
        b.run(strconv::itoa(n), function(mutable b: &testing::B) {
            let mutable c = test_config(b)
            let mutable blocks = ([Bloc])::with_capacity(2 * n + 3)
            blocks = blocks.appending(bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("cond", OP_ARG, c.config.types.bool, 0, nil), valu("x", OP_ARG, c.config.types.int64, 0, nil), goto("exit")))
            let mutable phi_args = ([string])::with_capacity(2 * n)
            {
                let mutable i = 0
                while i < n {
                    let cname = fmt::sprintf("c%d", i)
                    blocks = blocks.appending_all([bloc(fmt::sprintf("b%d", i), if_cond("cond", cname, "merge")), bloc(cname, goto("merge"))])
                    phi_args = phi_args.appending_all(["x", "x"])
                    i += 1
                }
            }
            blocks = blocks.appending_all([bloc("merge", valu("phi", OP_PHI, types::type_mem, 0, nil, phi_args...), goto("exit")), bloc("exit", exit("mem"))])
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    let fun = c.fun("entry", blocks...)
                    fuse_late(fun.f)
                    i += 1
                }
            }
        })
    }
}

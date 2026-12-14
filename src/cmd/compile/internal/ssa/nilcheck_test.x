// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/nilcheck_test.go
module ssa

import cmd.compile.internal.types
import strconv
import testing
import unsafe as _

//go:linkname benchmark_nil_check_deep1 cmd/compile/internal/ssa.BenchmarkNilCheckDeep1
export function benchmark_nil_check_deep1(b: &testing::B) {
    benchmark_nil_check_deep(b, 1)
}

//go:linkname benchmark_nil_check_deep10 cmd/compile/internal/ssa.BenchmarkNilCheckDeep10
export function benchmark_nil_check_deep10(b: &testing::B) {
    benchmark_nil_check_deep(b, 10)
}

//go:linkname benchmark_nil_check_deep100 cmd/compile/internal/ssa.BenchmarkNilCheckDeep100
export function benchmark_nil_check_deep100(b: &testing::B) {
    benchmark_nil_check_deep(b, 100)
}

//go:linkname benchmark_nil_check_deep1000 cmd/compile/internal/ssa.BenchmarkNilCheckDeep1000
export function benchmark_nil_check_deep1000(b: &testing::B) {
    benchmark_nil_check_deep(b, 1000)
}

//go:linkname benchmark_nil_check_deep10000 cmd/compile/internal/ssa.BenchmarkNilCheckDeep10000
export function benchmark_nil_check_deep10000(b: &testing::B) {
    benchmark_nil_check_deep(b, 10000)
}

//go:linkname benchmark_nil_check_deep cmd/compile/internal/ssa.benchmarkNilCheckDeep
// benchmark_nil_check_deep is a stress test of nilcheckelim.
// It uses the worst possible input: A linear string of
// nil checks, none of which can be eliminated.
// Run with multiple depths to observe big-O behavior.
function benchmark_nil_check_deep(mutable b: &testing::B, depth: integer) {
    let mutable c = test_config(b)
    let ptr_type = c.config.types.byte_ptr
    let mutable blocs: [Bloc] = nil
    blocs = blocs.appending(bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto(blockn(0))))
    {
        let mutable i = 0
        while i < depth {
            blocs = blocs.appending(bloc(blockn(i), valu(ptrn(i), OP_ADDR, ptr_type, 0, nil, "sb"), valu(booln(i), OP_IS_NON_NIL, c.config.types.bool, 0, nil, ptrn(i)), if_cond(booln(i), blockn(i + 1), "exit")))
            i += 1
        }
    }
    blocs = blocs.appending_all([bloc(blockn(depth), goto("exit")), bloc("exit", exit("mem"))])
    let fun = c.fun("entry", blocs...)
    check_func(fun.f)
    b.set_bytes(depth as int64)
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            nilcheckelim(fun.f)
            i += 1
        }
    }
}

function blockn(n: integer) -> string {
    return "b" + strconv::itoa(n)
}

function ptrn(n: integer) -> string {
    return "p" + strconv::itoa(n)
}

function booln(n: integer) -> string {
    return "c" + strconv::itoa(n)
}

//go:linkname is_nil_check cmd/compile/internal/ssa.isNilCheck
function is_nil_check(b: &Block) -> boolean {
    return b.kind == BLOCK_IF and b.controls[0].op == OP_IS_NON_NIL
}

//go:linkname test_nilcheck_simple cmd/compile/internal/ssa.TestNilcheckSimple
// test_nilcheck_simple verifies that a second repeated nilcheck is removed.
export function test_nilcheck_simple(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("bool1", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool1", "secondCheck", "exit")), bloc("secondCheck", valu("bool2", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool2", "extra", "exit")), bloc("extra", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    nilcheckelim(fun.f)
    fuse(fun.f, FUSE_TYPE_PLAIN)
    deadcode_inner(fun.f)
    check_func(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["secondCheck"] and is_nil_check(b) {
            t.errorf("secondCheck was not eliminated")
        }
    }
}

//go:linkname test_nilcheck_dom_order cmd/compile/internal/ssa.TestNilcheckDomOrder
// test_nilcheck_dom_order ensures that the nil check elimination isn't dependent
// on the order of the dominees.
export function test_nilcheck_dom_order(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("bool1", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool1", "secondCheck", "exit")), bloc("exit", exit("mem")), bloc("secondCheck", valu("bool2", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool2", "extra", "exit")), bloc("extra", goto("exit")))
    check_func(fun.f)
    nilcheckelim(fun.f)
    fuse(fun.f, FUSE_TYPE_PLAIN)
    deadcode_inner(fun.f)
    check_func(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["secondCheck"] and is_nil_check(b) {
            t.errorf("secondCheck was not eliminated")
        }
    }
}

//go:linkname test_nilcheck_addr cmd/compile/internal/ssa.TestNilcheckAddr
// test_nilcheck_addr verifies that nilchecks of OpAddr constructed values are removed.
export function test_nilcheck_addr(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_ADDR, ptr_type, 0, nil, "sb"), valu("bool1", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool1", "extra", "exit")), bloc("extra", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    nilcheckelim(fun.f)
    fuse(fun.f, FUSE_TYPE_PLAIN)
    deadcode_inner(fun.f)
    check_func(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["checkPtr"] and is_nil_check(b) {
            t.errorf("checkPtr was not eliminated")
        }
    }
}

//go:linkname test_nilcheck_add_ptr cmd/compile/internal/ssa.TestNilcheckAddPtr
// test_nilcheck_add_ptr verifies that nilchecks of OpAddPtr constructed values are removed.
export function test_nilcheck_add_ptr(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("off", OP_CONST64, c.config.types.int64, 20, nil), valu("ptr1", OP_ADD_PTR, ptr_type, 0, nil, "sb", "off"), valu("bool1", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool1", "extra", "exit")), bloc("extra", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    nilcheckelim(fun.f)
    fuse(fun.f, FUSE_TYPE_PLAIN)
    deadcode_inner(fun.f)
    check_func(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["checkPtr"] and is_nil_check(b) {
            t.errorf("checkPtr was not eliminated")
        }
    }
}

//go:linkname test_nilcheck_phi cmd/compile/internal/ssa.TestNilcheckPhi
// test_nilcheck_phi tests that nil checks of phis, for which all values are known to be
// non-nil are removed.
export function test_nilcheck_phi(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("sp", OP_SP, c.config.types.uintptr, 0, nil), valu("baddr", OP_LOCAL_ADDR, c.config.types.bool, 0, string_to_aux("b"), "sp", "mem"), valu("bool1", OP_LOAD, c.config.types.bool, 0, nil, "baddr", "mem"), if_cond("bool1", "b1", "b2")), bloc("b1", valu("ptr1", OP_ADDR, ptr_type, 0, nil, "sb"), goto("checkPtr")), bloc("b2", valu("ptr2", OP_ADDR, ptr_type, 0, nil, "sb"), goto("checkPtr")), bloc("checkPtr", valu("phi", OP_PHI, ptr_type, 0, nil, "ptr1", "ptr2"), valu("bool2", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "phi"), if_cond("bool2", "extra", "exit")), bloc("extra", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    nilcheckelim(fun.f)
    fuse(fun.f, FUSE_TYPE_PLAIN)
    deadcode_inner(fun.f)
    check_func(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["checkPtr"] and is_nil_check(b) {
            t.errorf("checkPtr was not eliminated")
        }
    }
}

//go:linkname test_nilcheck_keep_remove cmd/compile/internal/ssa.TestNilcheckKeepRemove
// test_nilcheck_keep_remove verifies that duplicate checks of the same pointer
// are removed, but checks of different pointers are not.
export function test_nilcheck_keep_remove(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("bool1", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool1", "differentCheck", "exit")), bloc("differentCheck", valu("ptr2", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("bool2", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr2"), if_cond("bool2", "secondCheck", "exit")), bloc("secondCheck", valu("bool3", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool3", "extra", "exit")), bloc("extra", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    nilcheckelim(fun.f)
    fuse(fun.f, FUSE_TYPE_PLAIN)
    deadcode_inner(fun.f)
    check_func(fun.f)
    let mutable found_different_check = false
    for b in fun.f.blocks {
        if b == fun.blocks["secondCheck"] and is_nil_check(b) {
            t.errorf("secondCheck was not eliminated")
        }
        if b == fun.blocks["differentCheck"] and is_nil_check(b) {
            found_different_check = true
        }
    }
    if not found_different_check {
        t.errorf("removed differentCheck, but shouldn't have")
    }
}

//go:linkname test_nilcheck_in_false_branch cmd/compile/internal/ssa.TestNilcheckInFalseBranch
// test_nilcheck_in_false_branch tests that nil checks in the false branch of a nilcheck
// block are *not* removed.
export function test_nilcheck_in_false_branch(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("bool1", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool1", "extra", "secondCheck")), bloc("secondCheck", valu("bool2", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool2", "extra", "thirdCheck")), bloc("thirdCheck", valu("bool3", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool3", "extra", "exit")), bloc("extra", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    nilcheckelim(fun.f)
    fuse(fun.f, FUSE_TYPE_PLAIN)
    deadcode_inner(fun.f)
    check_func(fun.f)
    let mutable found_second_check = false
    let mutable found_third_check = false
    for b in fun.f.blocks {
        if b == fun.blocks["secondCheck"] and is_nil_check(b) {
            found_second_check = true
        }
        if b == fun.blocks["thirdCheck"] and is_nil_check(b) {
            found_third_check = true
        }
    }
    if not found_second_check {
        t.errorf("removed secondCheck, but shouldn't have [false branch]")
    }
    if not found_third_check {
        t.errorf("removed thirdCheck, but shouldn't have [false branch]")
    }
}

//go:linkname test_nilcheck_user cmd/compile/internal/ssa.TestNilcheckUser
// test_nilcheck_user verifies that a user nil check that dominates a generated nil check
// wil remove the generated nil check.
export function test_nilcheck_user(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("nilptr", OP_CONST_NIL, ptr_type, 0, nil), valu("bool1", OP_NEQ_PTR, c.config.types.bool, 0, nil, "ptr1", "nilptr"), if_cond("bool1", "secondCheck", "exit")), bloc("secondCheck", valu("bool2", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool2", "extra", "exit")), bloc("extra", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    opt_inner(fun.f)
    nilcheckelim(fun.f)
    fuse(fun.f, FUSE_TYPE_PLAIN)
    deadcode_inner(fun.f)
    check_func(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["secondCheck"] and is_nil_check(b) {
            t.errorf("secondCheck was not eliminated")
        }
    }
}

//go:linkname test_nilcheck_bug cmd/compile/internal/ssa.TestNilcheckBug
// test_nilcheck_bug reproduces a bug in nilcheckelim found by compiling math/big
export function test_nilcheck_bug(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), goto("checkPtr")), bloc("checkPtr", valu("ptr1", OP_LOAD, ptr_type, 0, nil, "sb", "mem"), valu("nilptr", OP_CONST_NIL, ptr_type, 0, nil), valu("bool1", OP_NEQ_PTR, c.config.types.bool, 0, nil, "ptr1", "nilptr"), if_cond("bool1", "secondCheck", "couldBeNil")), bloc("couldBeNil", goto("secondCheck")), bloc("secondCheck", valu("bool2", OP_IS_NON_NIL, c.config.types.bool, 0, nil, "ptr1"), if_cond("bool2", "extra", "exit")), bloc("extra", valu("store", OP_STORE, types::type_mem, 0, ptr_type, "ptr1", "nilptr", "mem"), goto("exit")), bloc("exit", valu("phi", OP_PHI, types::type_mem, 0, nil, "mem", "store"), exit("phi")))
    check_func(fun.f)
    opt_inner(fun.f)
    nilcheckelim(fun.f)
    fuse(fun.f, FUSE_TYPE_PLAIN)
    deadcode_inner(fun.f)
    check_func(fun.f)
    let mutable found_second_check = false
    for b in fun.f.blocks {
        if b == fun.blocks["secondCheck"] and is_nil_check(b) {
            found_second_check = true
        }
    }
    if not found_second_check {
        t.errorf("secondCheck was eliminated, but shouldn't have")
    }
}

// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/ssa/dom_test.x
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

//x:linkname benchmark_dominators_linear cmd/compile/internal/ssa.BenchmarkDominatorsLinear
export function benchmark_dominators_linear(b: &testing::B) {
    benchmark_dominators(b, 10000, gen_linear)
}

//x:linkname benchmark_dominators_fwd_back cmd/compile/internal/ssa.BenchmarkDominatorsFwdBack
export function benchmark_dominators_fwd_back(b: &testing::B) {
    benchmark_dominators(b, 10000, gen_fwd_back)
}

//x:linkname benchmark_dominators_many_pred cmd/compile/internal/ssa.BenchmarkDominatorsManyPred
export function benchmark_dominators_many_pred(b: &testing::B) {
    benchmark_dominators(b, 10000, gen_many_pred)
}

//x:linkname benchmark_dominators_max_pred cmd/compile/internal/ssa.BenchmarkDominatorsMaxPred
export function benchmark_dominators_max_pred(b: &testing::B) {
    benchmark_dominators(b, 10000, gen_max_pred)
}

//x:linkname benchmark_dominators_max_pred_val cmd/compile/internal/ssa.BenchmarkDominatorsMaxPredVal
export function benchmark_dominators_max_pred_val(b: &testing::B) {
    benchmark_dominators(b, 10000, gen_max_pred_value)
}

type BlockGen = (integer) -> [Bloc]

//x:linkname gen_linear cmd/compile/internal/ssa.genLinear
// gen_linear creates an array of blocks that succeed one another
// b_n -> [b_n+1].
function gen_linear(size: integer) -> [Bloc] {
    let mutable blocs: [Bloc] = nil
    blocs = blocs.appending(bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto(blockn(0))))
    {
        let mutable i = 0
        while i < size {
            blocs = blocs.appending(bloc(blockn(i), goto(blockn(i + 1))))
            i += 1
        }
    }
    blocs = blocs.appending_all([bloc(blockn(size), goto("exit")), bloc("exit", exit("mem"))])
    return blocs
}

//x:linkname gen_fwd_back cmd/compile/internal/ssa.genFwdBack
// gen_fwd_back creates an array of blocks that alternate between
// b_n -> [b_n+1], b_n -> [b_n+1, b_n-1] , b_n -> [b_n+1, b_n+2]
function gen_fwd_back(size: integer) -> [Bloc] {
    let mutable blocs: [Bloc] = nil
    blocs = blocs.appending(bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), goto(blockn(0))))
    {
        let mutable i = 0
        while i < size {
            when i % 2 is {
                0 => {
                    blocs = blocs.appending(bloc(blockn(i), if_cond("p", blockn(i + 1), blockn(i + 2))))
                }
                1 => {
                    blocs = blocs.appending(bloc(blockn(i), if_cond("p", blockn(i + 1), blockn(i - 1))))
                }
            }
            i += 1
        }
    }
    blocs = blocs.appending_all([bloc(blockn(size), goto("exit")), bloc("exit", exit("mem"))])
    return blocs
}

//x:linkname gen_many_pred cmd/compile/internal/ssa.genManyPred
// gen_many_pred creates an array of blocks where 1/3rd have a successor of the
// first block, 1/3rd the last block, and the remaining third are plain.
function gen_many_pred(size: integer) -> [Bloc] {
    let mutable blocs: [Bloc] = nil
    blocs = blocs.appending(bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), goto(blockn(0))))
    {
        let mutable i = 0
        while i < size {
            when i % 3 is {
                0 => {
                    blocs = blocs.appending(bloc(blockn(i), valu("a", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), goto(blockn(i + 1))))
                }
                1 => {
                    blocs = blocs.appending(bloc(blockn(i), valu("a", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), if_cond("p", blockn(i + 1), blockn(0))))
                }
                2 => {
                    blocs = blocs.appending(bloc(blockn(i), valu("a", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), if_cond("p", blockn(i + 1), blockn(size))))
                }
            }
            i += 1
        }
    }
    blocs = blocs.appending_all([bloc(blockn(size), goto("exit")), bloc("exit", exit("mem"))])
    return blocs
}

//x:linkname gen_max_pred cmd/compile/internal/ssa.genMaxPred
// gen_max_pred maximizes the size of the 'exit' predecessor list.
function gen_max_pred(size: integer) -> [Bloc] {
    let mutable blocs: [Bloc] = nil
    blocs = blocs.appending(bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), goto(blockn(0))))
    {
        let mutable i = 0
        while i < size {
            blocs = blocs.appending(bloc(blockn(i), if_cond("p", blockn(i + 1), "exit")))
            i += 1
        }
    }
    blocs = blocs.appending_all([bloc(blockn(size), goto("exit")), bloc("exit", exit("mem"))])
    return blocs
}

//x:linkname gen_max_pred_value cmd/compile/internal/ssa.genMaxPredValue
// gen_max_pred_value is identical to genMaxPred but contains an
// additional value.
function gen_max_pred_value(size: integer) -> [Bloc] {
    let mutable blocs: [Bloc] = nil
    blocs = blocs.appending(bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), goto(blockn(0))))
    {
        let mutable i = 0
        while i < size {
            blocs = blocs.appending(bloc(blockn(i), valu("a", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), if_cond("p", blockn(i + 1), "exit")))
            i += 1
        }
    }
    blocs = blocs.appending_all([bloc(blockn(size), goto("exit")), bloc("exit", exit("mem"))])
    return blocs
}

//x:linkname dom_bench_res cmd/compile/internal/ssa.domBenchRes
// sink for benchmark
let mutable dom_bench_res: [&Block]

//x:linkname benchmark_dominators cmd/compile/internal/ssa.benchmarkDominators
function benchmark_dominators(mutable b: &testing::B, size: integer, bg: BlockGen) {
    let mutable c = test_config(b)
    let fun = c.fun("entry", bg(size)...)
    check_func(fun.f)
    b.set_bytes(size as int64)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            dom_bench_res = dominators(fun.f)
            i += 1
        }
    }
}

type DomFunc = (&Func) -> [&Block]

//x:linkname verify_dominators cmd/compile/internal/ssa.verifyDominators
// verify_dominators verifies that the dominators of fut (function under test)
// as determined by domFn, match the map node->dominator
function verify_dominators(mutable t: &testing::T, fut: Fun, dom_fn: DomFunc, doms: {string: string}) {
    let mutable block_names = ({&Block: string})::new()
    for (n, b) in fut.blocks {
        block_names[b] = n
    }
    let mutable calc_dom = dom_fn(fut.f)
    for (n, d) in doms {
        let (nblk, mutable ok) = fut.blocks[n]
        if not ok {
            t.errorf("invalid block name %s", n)
        }
        let (dblk, _re_0_1) = fut.blocks[d]
        ok = _re_0_1
        if not ok {
            t.errorf("invalid block name %s", d)
        }
        let dom_node = calc_dom[nblk.id]
        when {
            calc_dom[nblk.id] == dblk => {
                calc_dom[nblk.id] = nil
                continue
            }
            calc_dom[nblk.id] != dblk => {
                t.errorf("expected %s as dominator of %s, found %s", d, n, block_names[dom_node])
            }
            _ => {
                t.fatal("unexpected dominator condition")
            }
        }
    }
    for (id, d) in calc_dom {
        if d == nil {
            continue
        }
        for b in fut.blocks.values() {
            if b.id as integer == id {
                t.errorf("unexpected dominator of %s for %s", block_names[d], block_names[b])
            }
        }
    }
}

//x:linkname test_dominators_single_block cmd/compile/internal/ssa.TestDominatorsSingleBlock
export function test_dominators_single_block(t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), exit("mem")))
    let doms = ({string: string})::new()
    check_func(fun.f)
    verify_dominators(t, fun, dominators, doms)
    verify_dominators(t, fun, dominators_simple, doms)
}

//x:linkname test_dominators_simple cmd/compile/internal/ssa.TestDominatorsSimple
export function test_dominators_simple(t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto("a")), bloc("a", goto("b")), bloc("b", goto("c")), bloc("c", goto("exit")), bloc("exit", exit("mem")))
    let doms: {string: string} = { "a": "entry", "b": "a", "c": "b", "exit": "c" }
    check_func(fun.f)
    verify_dominators(t, fun, dominators, doms)
    verify_dominators(t, fun, dominators_simple, doms)
}

//x:linkname test_dominators_mult_pred_fwd cmd/compile/internal/ssa.TestDominatorsMultPredFwd
export function test_dominators_mult_pred_fwd(t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), if_cond("p", "a", "c")), bloc("a", if_cond("p", "b", "c")), bloc("b", goto("c")), bloc("c", goto("exit")), bloc("exit", exit("mem")))
    let doms: {string: string} = { "a": "entry", "b": "a", "c": "entry", "exit": "c" }
    check_func(fun.f)
    verify_dominators(t, fun, dominators, doms)
    verify_dominators(t, fun, dominators_simple, doms)
}

//x:linkname test_dominators_dead_code cmd/compile/internal/ssa.TestDominatorsDeadCode
export function test_dominators_dead_code(t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 0, nil), if_cond("p", "b3", "b5")), bloc("b2", exit("mem")), bloc("b3", goto("b2")), bloc("b4", goto("b2")), bloc("b5", goto("b2")))
    let doms: {string: string} = { "b2": "entry", "b3": "entry", "b5": "entry" }
    check_func(fun.f)
    verify_dominators(t, fun, dominators, doms)
    verify_dominators(t, fun, dominators_simple, doms)
}

//x:linkname test_dominators_mult_pred_rev cmd/compile/internal/ssa.TestDominatorsMultPredRev
export function test_dominators_mult_pred_rev(t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", goto("first")), bloc("first", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), goto("a")), bloc("a", if_cond("p", "b", "first")), bloc("b", goto("c")), bloc("c", if_cond("p", "exit", "b")), bloc("exit", exit("mem")))
    let doms: {string: string} = { "first": "entry", "a": "first", "b": "a", "c": "b", "exit": "c" }
    check_func(fun.f)
    verify_dominators(t, fun, dominators, doms)
    verify_dominators(t, fun, dominators_simple, doms)
}

//x:linkname test_dominators_mult_pred cmd/compile/internal/ssa.TestDominatorsMultPred
export function test_dominators_mult_pred(t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), if_cond("p", "a", "c")), bloc("a", if_cond("p", "b", "c")), bloc("b", goto("c")), bloc("c", if_cond("p", "b", "exit")), bloc("exit", exit("mem")))
    let doms: {string: string} = { "a": "entry", "b": "entry", "c": "entry", "exit": "c" }
    check_func(fun.f)
    verify_dominators(t, fun, dominators, doms)
    verify_dominators(t, fun, dominators_simple, doms)
}

//x:linkname test_infinite_loop cmd/compile/internal/ssa.TestInfiniteLoop
export function test_infinite_loop(t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), goto("a")), bloc("a", goto("b")), bloc("b", goto("a")))
    check_func(fun.f)
    let doms: {string: string} = { "a": "entry", "b": "a" }
    verify_dominators(t, fun, dominators, doms)
}

//x:linkname test_dom_tricky cmd/compile/internal/ssa.TestDomTricky
export function test_dom_tricky(t: &testing::T) {
    let doms: {string: string} = { "4": "1", "2": "4", "5": "4", "11": "4", "15": "4", "10": "15", "19": "15" }
    let if4 = ([string; 2]) { "2", "5" }
    let if5 = ([string; 2]) { "15", "11" }
    let if15 = ([string; 2]) { "19", "10" }
    {
        let mutable i = 0
        while i < 8 {
            let a = 1 & i
            let b = (1 & i) >> 1
            let c = (1 & i) >> 2
            let mutable cfg = test_config(t)
            let fun = cfg.fun("1", bloc("1", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), goto("4")), bloc("2", goto("11")), bloc("4", if_cond("p", if4[a], if4[1 - a])), bloc("5", if_cond("p", if5[b], if5[1 - b])), bloc("10", exit("mem")), bloc("11", goto("15")), bloc("15", if_cond("p", if15[c], if15[1 - c])), bloc("19", goto("10")))
            check_func(fun.f)
            verify_dominators(t, fun, dominators, doms)
            verify_dominators(t, fun, dominators_simple, doms)
            i += 1
        }
    }
}

//x:linkname generate_dominator_map cmd/compile/internal/ssa.generateDominatorMap
// generate_dominator_map uses dominatorsSimple to obtain a
// reference dominator tree for testing faster algorithms.
function generate_dominator_map(fut: Fun) -> {string: string} {
    let mutable block_names = ({&Block: string})::new()
    for (n, b) in fut.blocks {
        block_names[b] = n
    }
    let reference_dom = dominators_simple(fut.f)
    let mutable doms = ({string: string})::new()
    for b in fut.f.blocks {
        {
            let d = reference_dom[b.id]
            if d != nil {
                doms[block_names[b]] = block_names[d]
            }
        }
    }
    return doms
}

//x:linkname test_dominators_post_tricky_a cmd/compile/internal/ssa.TestDominatorsPostTrickyA
export function test_dominators_post_tricky_a(t: &testing::T) {
    test_dominators_post_tricky(t, "b8", "b11", "b10", "b8", "b14", "b15")
}

//x:linkname test_dominators_post_tricky_b cmd/compile/internal/ssa.TestDominatorsPostTrickyB
export function test_dominators_post_tricky_b(t: &testing::T) {
    test_dominators_post_tricky(t, "b11", "b8", "b10", "b8", "b14", "b15")
}

//x:linkname test_dominators_post_tricky_c cmd/compile/internal/ssa.TestDominatorsPostTrickyC
export function test_dominators_post_tricky_c(t: &testing::T) {
    test_dominators_post_tricky(t, "b8", "b11", "b8", "b10", "b14", "b15")
}

//x:linkname test_dominators_post_tricky_d cmd/compile/internal/ssa.TestDominatorsPostTrickyD
export function test_dominators_post_tricky_d(t: &testing::T) {
    test_dominators_post_tricky(t, "b11", "b8", "b8", "b10", "b14", "b15")
}

//x:linkname test_dominators_post_tricky_e cmd/compile/internal/ssa.TestDominatorsPostTrickyE
export function test_dominators_post_tricky_e(t: &testing::T) {
    test_dominators_post_tricky(t, "b8", "b11", "b10", "b8", "b15", "b14")
}

//x:linkname test_dominators_post_tricky_f cmd/compile/internal/ssa.TestDominatorsPostTrickyF
export function test_dominators_post_tricky_f(t: &testing::T) {
    test_dominators_post_tricky(t, "b11", "b8", "b10", "b8", "b15", "b14")
}

//x:linkname test_dominators_post_tricky_g cmd/compile/internal/ssa.TestDominatorsPostTrickyG
export function test_dominators_post_tricky_g(t: &testing::T) {
    test_dominators_post_tricky(t, "b8", "b11", "b8", "b10", "b15", "b14")
}

//x:linkname test_dominators_post_tricky_h cmd/compile/internal/ssa.TestDominatorsPostTrickyH
export function test_dominators_post_tricky_h(t: &testing::T) {
    test_dominators_post_tricky(t, "b11", "b8", "b8", "b10", "b15", "b14")
}

//x:linkname test_dominators_post_tricky cmd/compile/internal/ssa.testDominatorsPostTricky
function test_dominators_post_tricky(t: &testing::T, b7then: string, b7else: string, b12then: string, b12else: string, b13then: string, b13else: string) {
    let mutable c = test_config(t)
    let fun = c.fun("b1", bloc("b1", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("p", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), if_cond("p", "b3", "b2")), bloc("b3", if_cond("p", "b5", "b6")), bloc("b5", goto("b7")), bloc("b7", if_cond("p", b7then, b7else)), bloc("b8", goto("b13")), bloc("b13", if_cond("p", b13then, b13else)), bloc("b14", goto("b10")), bloc("b15", goto("b16")), bloc("b16", goto("b9")), bloc("b9", goto("b7")), bloc("b11", goto("b12")), bloc("b12", if_cond("p", b12then, b12else)), bloc("b10", goto("b6")), bloc("b6", goto("b17")), bloc("b17", goto("b18")), bloc("b18", if_cond("p", "b22", "b19")), bloc("b22", goto("b23")), bloc("b23", if_cond("p", "b21", "b19")), bloc("b19", if_cond("p", "b24", "b25")), bloc("b24", goto("b26")), bloc("b26", goto("b25")), bloc("b25", if_cond("p", "b27", "b29")), bloc("b27", goto("b30")), bloc("b30", goto("b28")), bloc("b29", goto("b31")), bloc("b31", goto("b28")), bloc("b28", if_cond("p", "b32", "b33")), bloc("b32", goto("b21")), bloc("b21", goto("b47")), bloc("b47", if_cond("p", "b45", "b46")), bloc("b45", goto("b48")), bloc("b48", goto("b49")), bloc("b49", if_cond("p", "b50", "b51")), bloc("b50", goto("b52")), bloc("b52", goto("b53")), bloc("b53", goto("b51")), bloc("b51", goto("b54")), bloc("b54", goto("b46")), bloc("b46", exit("mem")), bloc("b33", goto("b34")), bloc("b34", goto("b37")), bloc("b37", if_cond("p", "b35", "b36")), bloc("b35", goto("b38")), bloc("b38", goto("b39")), bloc("b39", if_cond("p", "b40", "b41")), bloc("b40", goto("b42")), bloc("b42", goto("b43")), bloc("b43", goto("b41")), bloc("b41", goto("b44")), bloc("b44", goto("b36")), bloc("b36", goto("b20")), bloc("b20", goto("b18")), bloc("b2", goto("b4")), bloc("b4", exit("mem")))
    check_func(fun.f)
    let doms = generate_dominator_map(fun)
    verify_dominators(t, fun, dominators, doms)
}

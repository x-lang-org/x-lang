// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/passbm_test.go
module ssa

import cmd.compile.internal.types
import fmt
import testing
import unsafe as _

const BLOCK_COUNT = 1000

const PASS_COUNT = 15000

type PassFunc = (&Func) -> unit

//go:linkname benchmark_dse_pass cmd/compile/internal/ssa.BenchmarkDSEPass
export function benchmark_dse_pass(b: &testing::B) {
    bench_fn_pass(b, dse, BLOCK_COUNT, gen_function)
}

//go:linkname benchmark_dse_pass_block cmd/compile/internal/ssa.BenchmarkDSEPassBlock
export function benchmark_dse_pass_block(b: &testing::B) {
    bench_fn_block(b, dse, gen_function)
}

//go:linkname benchmark_cse_pass cmd/compile/internal/ssa.BenchmarkCSEPass
export function benchmark_cse_pass(b: &testing::B) {
    bench_fn_pass(b, cse, BLOCK_COUNT, gen_function)
}

//go:linkname benchmark_cse_pass_block cmd/compile/internal/ssa.BenchmarkCSEPassBlock
export function benchmark_cse_pass_block(b: &testing::B) {
    bench_fn_block(b, cse, gen_function)
}

//go:linkname benchmark_deadcode_pass cmd/compile/internal/ssa.BenchmarkDeadcodePass
export function benchmark_deadcode_pass(b: &testing::B) {
    bench_fn_pass(b, deadcode_inner, BLOCK_COUNT, gen_function)
}

//go:linkname benchmark_deadcode_pass_block cmd/compile/internal/ssa.BenchmarkDeadcodePassBlock
export function benchmark_deadcode_pass_block(b: &testing::B) {
    bench_fn_block(b, deadcode_inner, gen_function)
}

function multi(f: &Func) {
    cse(f)
    dse(f)
    deadcode_inner(f)
}

//go:linkname benchmark_multi_pass cmd/compile/internal/ssa.BenchmarkMultiPass
export function benchmark_multi_pass(b: &testing::B) {
    bench_fn_pass(b, multi, BLOCK_COUNT, gen_function)
}

//go:linkname benchmark_multi_pass_block cmd/compile/internal/ssa.BenchmarkMultiPassBlock
export function benchmark_multi_pass_block(b: &testing::B) {
    bench_fn_block(b, multi, gen_function)
}

//go:linkname bench_fn_pass cmd/compile/internal/ssa.benchFnPass
// bench_fn_pass runs passFunc b.N times across a single function.
function bench_fn_pass(mutable b: &testing::B, fn: PassFunc, size: integer, bg: BlockGen) {
    b.report_allocs()
    let mutable c = test_config(b)
    let fun = c.fun("entry", bg(size)...)
    check_func(fun.f)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            fn(fun.f)
            b.stop_timer()
            check_func(fun.f)
            b.start_timer()
            i += 1
        }
    }
}

//go:linkname bench_fn_block cmd/compile/internal/ssa.benchFnBlock
// bench_fn_block runs passFunc across a function with b.N blocks.
function bench_fn_block(mutable b: &testing::B, fn: PassFunc, bg: BlockGen) {
    b.report_allocs()
    let mutable c = test_config(b)
    let fun = c.fun("entry", bg(b.n)...)
    check_func(fun.f)
    b.reset_timer()
    {
        let mutable i = 0
        while i < PASS_COUNT {
            fn(fun.f)
            i += 1
        }
    }
    b.stop_timer()
}

//go:linkname gen_function cmd/compile/internal/ssa.genFunction
function gen_function(size: integer) -> [Bloc] {
    let mutable blocs: [Bloc] = nil
    let mutable elem_type = types::types[types::TINT64]
    let ptr_type = elem_type.ptr_to()
    let valn = function(s: string, m: integer, n: integer) -> string {
        return fmt::sprintf("%s%d-%d", s, m, n)
    }
    blocs = blocs.appending(bloc("entry", valu(valn("store", 0, 4), OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, types::types[types::TUINTPTR], 0, nil), goto(blockn(1))))
    {
        let mutable i = 1
        while i < size + 1 {
            blocs = blocs.appending(bloc(blockn(i), valu(valn("v", i, 0), OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), valu(valn("addr", i, 1), OP_ADDR, ptr_type, 0, nil, "sb"), valu(valn("addr", i, 2), OP_ADDR, ptr_type, 0, nil, "sb"), valu(valn("addr", i, 3), OP_ADDR, ptr_type, 0, nil, "sb"), valu(valn("zero", i, 1), OP_ZERO, types::type_mem, 8, elem_type, valn("addr", i, 3), valn("store", i - 1, 4)), valu(valn("store", i, 1), OP_STORE, types::type_mem, 0, elem_type, valn("addr", i, 1), valn("v", i, 0), valn("zero", i, 1)), valu(valn("store", i, 2), OP_STORE, types::type_mem, 0, elem_type, valn("addr", i, 2), valn("v", i, 0), valn("store", i, 1)), valu(valn("store", i, 3), OP_STORE, types::type_mem, 0, elem_type, valn("addr", i, 1), valn("v", i, 0), valn("store", i, 2)), valu(valn("store", i, 4), OP_STORE, types::type_mem, 0, elem_type, valn("addr", i, 3), valn("v", i, 0), valn("store", i, 3)), goto(blockn(i + 1))))
            i += 1
        }
    }
    blocs = blocs.appending_all([bloc(blockn(size + 1), goto("exit")), bloc("exit", exit("store0-4"))])
    return blocs
}

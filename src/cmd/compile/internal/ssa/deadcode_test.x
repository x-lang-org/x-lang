// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/deadcode_test.go
module ssa

import cmd.compile.internal.types
import fmt
import strconv
import testing
import unsafe as _

//go:linkname test_dead_loop cmd/compile/internal/ssa.TestDeadLoop
export function test_dead_loop(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto("exit")), bloc("exit", exit("mem")), bloc("deadblock", valu("deadval", OP_CONST_BOOL, c.config.types.bool, 1, nil), if_cond("deadval", "deadblock", "exit")))
    check_func(fun.f)
    deadcode(fun.f)
    check_func(fun.f)
    for b in fun.f.blocks {
        if b == fun.blocks["deadblock"] {
            t.errorf("dead block not removed")
        }
        for v in b.values {
            if v == fun.values["deadval"] {
                t.errorf("control value of dead block not removed")
            }
        }
    }
}

//go:linkname test_dead_value cmd/compile/internal/ssa.TestDeadValue
export function test_dead_value(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("deadval", OP_CONST64, c.config.types.int64, 37, nil), goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    deadcode(fun.f)
    check_func(fun.f)
    for b in fun.f.blocks {
        for v in b.values {
            if v == fun.values["deadval"] {
                t.errorf("dead value not removed")
            }
        }
    }
}

//go:linkname test_never_taken cmd/compile/internal/ssa.TestNeverTaken
export function test_never_taken(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("cond", OP_CONST_BOOL, c.config.types.bool, 0, nil), valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), if_cond("cond", "then", "else")), bloc("then", goto("exit")), bloc("else", goto("exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    opt(fun.f)
    deadcode(fun.f)
    check_func(fun.f)
    if fun.blocks["entry"].kind != BLOCK_PLAIN {
        t.errorf("if(false) not simplified")
    }
    for b in fun.f.blocks {
        if b == fun.blocks["then"] {
            t.errorf("then block still present")
        }
        for v in b.values {
            if v == fun.values["cond"] {
                t.errorf("constant condition still present")
            }
        }
    }
}

//go:linkname test_nested_dead_blocks cmd/compile/internal/ssa.TestNestedDeadBlocks
export function test_nested_dead_blocks(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("cond", OP_CONST_BOOL, c.config.types.bool, 0, nil), if_cond("cond", "b2", "b4")), bloc("b2", if_cond("cond", "b3", "b4")), bloc("b3", if_cond("cond", "b3", "b4")), bloc("b4", if_cond("cond", "b3", "exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    opt(fun.f)
    check_func(fun.f)
    deadcode(fun.f)
    check_func(fun.f)
    if fun.blocks["entry"].kind != BLOCK_PLAIN {
        t.errorf("if(false) not simplified")
    }
    for b in fun.f.blocks {
        if b == fun.blocks["b2"] {
            t.errorf("b2 block still present")
        }
        if b == fun.blocks["b3"] {
            t.errorf("b3 block still present")
        }
        for v in b.values {
            if v == fun.values["cond"] {
                t.errorf("constant condition still present")
            }
        }
    }
}

//go:linkname benchmark_dead_code cmd/compile/internal/ssa.BenchmarkDeadCode
export function benchmark_dead_code(mutable b: &testing::B) {
    for n in ([integer; 7]) { 1, 10, 100, 1000, 10000, 100000, 200000 } {
        b.run(strconv::itoa(n), function(mutable b: &testing::B) {
            let mutable c = test_config(b)
            let mutable blocks = ([Bloc])::with_capacity(n + 2)
            blocks = blocks.appending(bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), goto("exit")))
            blocks = blocks.appending(bloc("exit", exit("mem")))
            {
                let mutable i = 0
                while i < n {
                    blocks = blocks.appending(bloc(fmt::sprintf("dead%d", i), goto("exit")))
                    i += 1
                }
            }
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    let fun = c.fun("entry", blocks...)
                    deadcode(fun.f)
                    i += 1
                }
            }
        })
    }
}

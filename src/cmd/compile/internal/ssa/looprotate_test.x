// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/looprotate_test.go
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

//go:linkname test_loop_rotate_nested cmd/compile/internal/ssa.TestLoopRotateNested
export function test_loop_rotate_nested(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("constTrue", OP_CONST_BOOL, types::types[types::TBOOL], 1, nil), goto("outerHeader")), bloc("outerHeader", if_cond("constTrue", "outerBody", "outerExit")), bloc("outerBody", goto("innerHeader")), bloc("innerHeader", if_cond("constTrue", "innerBody", "innerExit")), bloc("innerBody", goto("innerTop")), bloc("innerTop", goto("innerHeader")), bloc("innerExit", goto("outerTop")), bloc("outerTop", goto("outerHeader")), bloc("outerExit", exit("mem")))
    let mutable block_name = ([string])::with_length(fun.f.blocks.length() + 1)
    for (name, block) in fun.blocks {
        block_name[block.id] = name
    }
    check_func(fun.f)
    loop_rotate(fun.f)
    check_func(fun.f)
    let expected = [
        "entry", "outerTop", "outerHeader", "outerBody", "innerTop", "innerHeader", "innerBody",
        "innerExit", "outerExit"
    ]
    if expected.length() != fun.f.blocks.length() {
        t.fatalf("expected %d blocks, found %d", expected.length(), fun.f.blocks.length())
    }
    for (i, b) in fun.f.blocks {
        if expected[i] != block_name[b.id] {
            t.errorf("position %d: expected %s, found %s", i, expected[i], block_name[b.id])
        }
    }
}

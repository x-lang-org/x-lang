// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/licm_test.go
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

//go:linkname test_licm cmd/compile/internal/ssa.TestLICM
export function test_licm(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sp", OP_SP, c.config.types.uintptr, 0, nil), valu("a", OP_CONST64, c.config.types.int64, 14, nil), goto("loop")), bloc("loop", valu("b", OP_AMD64_MOV_QCONST, c.config.types.int64, 26, nil), valu("sum", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "a", "b"), valu("load", OP_LOAD, c.config.types.byte_ptr, 0, nil, "sp", "mem"), valu("nilptr", OP_CONST_NIL, c.config.types.byte_ptr, 0, nil), valu("bool", OP_NEQ_PTR, c.config.types.bool, 0, nil, "load", "nilptr"), if_cond("bool", "loop", "exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    licm(fun.f)
    check_func(fun.f)
    let b = fun.blocks["entry"]
    if b.values.length() != 5 {
        t.errorf("loop invariant code wasn't lifted, but should have")
    }
}

//go:linkname test_licm_new_block cmd/compile/internal/ssa.TestLICMNewBlock
export function test_licm_new_block(mutable t: &testing::T) {
    let mutable c = test_config(t)
    let fun = c.fun("entry", bloc("entry", valu("mem", OP_INIT_MEM, types::type_mem, 0, nil), valu("sp", OP_SP, c.config.types.uintptr, 0, nil), valu("a", OP_CONST64, c.config.types.int64, 14, nil), valu("bool2", OP_CONST_BOOL, c.config.types.bool, 0, nil), if_cond("bool2", "loop", "exit")), bloc("loop", valu("b", OP_AMD64_MOV_QCONST, c.config.types.int64, 26, nil), valu("sum", OP_AMD64_ADDQ, c.config.types.int64, 0, nil, "a", "b"), valu("load", OP_LOAD, c.config.types.byte_ptr, 0, nil, "sp", "mem"), valu("nilptr", OP_CONST_NIL, c.config.types.byte_ptr, 0, nil), valu("bool", OP_NEQ_PTR, c.config.types.bool, 0, nil, "load", "nilptr"), if_cond("bool", "loop", "exit")), bloc("exit", exit("mem")))
    check_func(fun.f)
    licm(fun.f)
    check_func(fun.f)
    let b = fun.blocks["entry"].succs[0].b
    if b.values.length() != 2 {
        t.errorf("loop invariant code wasn't lifted, but should have")
    }
}

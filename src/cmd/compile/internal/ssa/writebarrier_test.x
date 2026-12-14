// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/writebarrier_test.go
module ssa

import cmd.compile.internal.types
import testing
import unsafe as _

//go:linkname test_write_barrier_store_order cmd/compile/internal/ssa.TestWriteBarrierStoreOrder
export function test_write_barrier_store_order(t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("sp", OP_SP, c.config.types.uintptr, 0, nil), valu("v", OP_CONST_NIL, ptr_type, 0, nil), valu("addr1", OP_ADDR, ptr_type, 0, nil, "sb"), valu("wb2", OP_STORE, types::type_mem, 0, ptr_type, "addr1", "v", "wb1"), valu("wb1", OP_STORE, types::type_mem, 0, ptr_type, "addr1", "v", "start"), goto("exit")), bloc("exit", exit("wb2")))
    check_func(fun.f)
    writebarrier(fun.f)
    check_func(fun.f)
}

//go:linkname test_write_barrier_phi cmd/compile/internal/ssa.TestWriteBarrierPhi
export function test_write_barrier_phi(t: &testing::T) {
    let mutable c = test_config(t)
    let ptr_type = c.config.types.byte_ptr
    let fun = c.fun("entry", bloc("entry", valu("start", OP_INIT_MEM, types::type_mem, 0, nil), valu("sb", OP_SB, c.config.types.uintptr, 0, nil), valu("sp", OP_SP, c.config.types.uintptr, 0, nil), goto("loop")), bloc("loop", valu("phi", OP_PHI, types::type_mem, 0, nil, "start", "wb"), valu("v", OP_CONST_NIL, ptr_type, 0, nil), valu("addr", OP_ADDR, ptr_type, 0, nil, "sb"), valu("wb", OP_STORE, types::type_mem, 0, ptr_type, "addr", "v", "phi"), goto("loop")))
    check_func(fun.f)
    writebarrier(fun.f)
    check_func(fun.f)
}

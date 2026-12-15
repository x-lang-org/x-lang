// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/abi/export_test.x
module abi

import unsafe as _

//x:linkname func_pc_test_fn internal/abi.FuncPCTestFn
export extern function func_pc_test_fn()

//x:linkname func_pc_test_fn_addr internal/abi.FuncPCTestFnAddr
export let mutable func_pc_test_fn_addr: uintptr

//x:linkname func_pc_test internal/abi.FuncPCTest
//x:noinline
export function func_pc_test() -> uintptr {
    return func_pcabi0(func_pc_test_fn)
}

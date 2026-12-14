// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/export_test.go
module abi

export extern function func_pc_test_fn()

export let mutable func_pc_test_fn_addr: uintptr = 0

//go:noinline
export function func_pc_test() -> uintptr {
    return func_pcabi0(func_pc_test_fn)
}

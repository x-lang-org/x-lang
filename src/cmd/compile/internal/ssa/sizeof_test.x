// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/sizeof_test.go
module ssa

import reflect
import testing
import unsafe

//go:linkname test_sizeof cmd/compile/internal/ssa.TestSizeof
export function test_sizeof(mutable t: &testing::T) {
    const _64BIT = unsafe::sizeof(0 as uintptr) == 8
    let tests: [struct { val: any, _32bit: uintptr, _64bit: uintptr }] = [struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Value {}, _32bit: 72, _64bit: 112 }, struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Block {}, _32bit: 168, _64bit: 312 }, struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: LocalSlot {}, _32bit: 28, _64bit: 40 }, struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: ValState {}, _32bit: 36, _64bit: 48 }]
    for tt in tests {
        let mutable want = tt._32bit
        if _64BIT {
            want = tt._64bit
        }
        let got = reflect::type_of(tt.val).size()
        if want != got {
            t.errorf("unsafe.Sizeof(%T) = %d, want %d", tt.val, got, want)
        }
    }
}

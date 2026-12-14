// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/sizeof_test.go
module runtime_test

import reflect
import runtime
import testing
import unsafe

//go:linkname test_sizeof runtime.TestSizeof
export function test_sizeof(mutable t: &testing::T) {
    const _64BIT = unsafe::sizeof(0 as uintptr) == 8
    const XREG = unsafe::sizeof(runtime::XRegPerG {})
    let tests: [struct { val: any, _32bit: uintptr, _64bit: uintptr }] = [struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: runtime::G {}, _32bit: 288 + XREG, _64bit: 448 + XREG }, struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: runtime::Sudog {}, _32bit: 64, _64bit: 104 }]
    if XREG > runtime::ptr_size {
        t.errorf("unsafe.Sizeof(xRegPerG) = %d, want <= %d", XREG, runtime::ptr_size)
    }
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

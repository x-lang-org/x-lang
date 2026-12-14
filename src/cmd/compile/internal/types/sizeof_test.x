// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types/sizeof_test.go
module types

import reflect
import testing
import unsafe

export function test_sizeof(mutable t: &testing::T) {
    const _64BIT = unsafe::sizeof(0 as uintptr) == 8
    let tests: [struct { val: any, _32bit: uintptr, _64bit: uintptr }] = [
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Sym {}, _32bit: 32, _64bit: 64 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Type {}, _32bit: 60, _64bit: 96 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Map {}, _32bit: 12, _64bit: 24 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Forward {}, _32bit: 20, _64bit: 32 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Func {}, _32bit: 32, _64bit: 56 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Struct {}, _32bit: 12, _64bit: 24 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Interface {}, _32bit: 0, _64bit: 0 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Chan {}, _32bit: 8, _64bit: 16 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Array {}, _32bit: 12, _64bit: 16 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: FuncArgs {}, _32bit: 4, _64bit: 8 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: ChanArgs {}, _32bit: 4, _64bit: 8 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Ptr {}, _32bit: 4, _64bit: 8 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Slice {}, _32bit: 4, _64bit: 8 }
    ]
    for tt in tests {
        let mutable want = tt._32bit
        if _64BIT {
            want = tt._64bit
        }
        let got = reflect::type_of(tt.val).size()
        if want != got {
            t.common.errorf("unsafe.Sizeof(%T) = %d, want %d", tt.val, got, want)
        }
    }
}

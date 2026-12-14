// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/sizeof_test.go
module types

import reflect
import testing

// Signal size changes of important structures.
export function test_sizeof(mutable t: &testing::T) {
    const _64BIT = ~(0 as uint) >> 32 != 0
    let tests: [struct { val: any, _32bit: uintptr, _64bit: uintptr }] = [
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Basic {}, _32bit: 16, _64bit: 32 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Array {}, _32bit: 16, _64bit: 24 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Slice {}, _32bit: 8, _64bit: 16 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Struct {}, _32bit: 24, _64bit: 48 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Pointer {}, _32bit: 8, _64bit: 16 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Tuple {}, _32bit: 12, _64bit: 24 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Signature {}, _32bit: 32, _64bit: 64 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Union {}, _32bit: 12, _64bit: 24 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Interface {}, _32bit: 40, _64bit: 80 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Map {}, _32bit: 16, _64bit: 32 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Chan {}, _32bit: 12, _64bit: 24 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Named {}, _32bit: 68, _64bit: 128 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: TypeParam {}, _32bit: 28, _64bit: 48 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Term_inner {}, _32bit: 12, _64bit: 24 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: PkgName {}, _32bit: 40, _64bit: 80 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Const {}, _32bit: 44, _64bit: 88 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: TypeName {}, _32bit: 36, _64bit: 72 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Var {}, _32bit: 44, _64bit: 88 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Func {}, _32bit: 44, _64bit: 88 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Label {}, _32bit: 40, _64bit: 80 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Builtin {}, _32bit: 40, _64bit: 80 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Nil {}, _32bit: 36, _64bit: 72 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Scope {}, _32bit: 44, _64bit: 88 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: Package {}, _32bit: 44, _64bit: 88 },
        struct { val: any, _32bit: uintptr, _64bit: uintptr } { val: TypeSet {}, _32bit: 28, _64bit: 56 }
    ]
    for test in tests {
        let got = reflect::type_of(test.val).size()
        let mutable want = test._32bit
        if _64BIT {
            want = test._64bit
        }
        if got != want {
            t.common.errorf("unsafe.Sizeof(%T) = %d, want %d", test.val, got, want)
        }
    }
}

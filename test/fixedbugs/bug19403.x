// run
// Copyright 2017 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test for golang.org/issue/19403.
// F15 should not be clobbered by float-to-int conversion on ARM.
// This test requires enough locals that can be put in registers that the compiler can choose to use F15.

// X 0.0.1 — test/fixedbugs/bug19403.x
module main

let count: float32 = 16

let mutable i0: integer

let mutable i1: integer

let mutable i2: integer

let mutable i3: integer

let mutable i4: integer

let mutable i5: integer

let mutable i6: integer

let mutable i7: integer

let mutable i8: integer

let mutable i9: integer

let mutable i10: integer

let mutable i11: integer

let mutable i12: integer

let mutable i13: integer

let mutable i14: integer

let mutable i15: integer

let mutable i16: integer

function main() {
    let f0: float32 = 0.0
    let f1: float32 = 1.0
    let f2: float32 = 2.0
    let f3: float32 = 3.0
    let f4: float32 = 4.0
    let f5: float32 = 5.0
    let f6: float32 = 6.0
    let f7: float32 = 7.0
    let f8: float32 = 8.0
    let f9: float32 = 9.0
    let f10: float32 = 10.0
    let f11: float32 = 11.0
    let f12: float32 = 12.0
    let f13: float32 = 13.0
    let f14: float32 = 14.0
    let f15: float32 = 15.0
    let f16: float32 = 16.0
    i0 = f0 as integer
    i1 = f1 as integer
    i2 = f2 as integer
    i3 = f3 as integer
    i4 = f4 as integer
    i5 = f5 as integer
    i6 = f6 as integer
    i7 = f7 as integer
    i8 = f8 as integer
    i9 = f9 as integer
    i10 = f10 as integer
    i11 = f11 as integer
    i12 = f12 as integer
    i13 = f13 as integer
    i14 = f14 as integer
    i15 = f15 as integer
    i16 = f16 as integer
    if f16 != count {
        panic("fail")
    }
    count -= 1
    if f15 != count {
        panic("fail")
    }
    count -= 1
    if f14 != count {
        panic("fail")
    }
    count -= 1
    if f13 != count {
        panic("fail")
    }
    count -= 1
    if f12 != count {
        panic("fail")
    }
    count -= 1
    if f11 != count {
        panic("fail")
    }
    count -= 1
    if f10 != count {
        panic("fail")
    }
    count -= 1
    if f9 != count {
        panic("fail")
    }
    count -= 1
    if f8 != count {
        panic("fail")
    }
    count -= 1
    if f7 != count {
        panic("fail")
    }
    count -= 1
    if f6 != count {
        panic("fail")
    }
    count -= 1
    if f5 != count {
        panic("fail")
    }
    count -= 1
    if f4 != count {
        panic("fail")
    }
    count -= 1
    if f3 != count {
        panic("fail")
    }
    count -= 1
    if f2 != count {
        panic("fail")
    }
    count -= 1
    if f1 != count {
        panic("fail")
    }
    count -= 1
    if f0 != count {
        panic("fail")
    }
    count -= 1
}

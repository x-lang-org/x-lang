// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo

// X 0.0.1 — test/fixedbugs/issue51733.x
module main

import log
import runtime.cgo
import unsafe

export struct S {
    _incomplete: cgo::Incomplete,
}

function main() {
    let p = 0x8000 as uintptr as unsafe::Pointer as &S
    let v: any = p
    let mutable p2 = assert_as<&S>(v)
    if p != p2 {
        log::fatalf("%p != %p", p as unsafe::Pointer, p2 as unsafe::Pointer)
    }
    p2 = type_assert<&S>(v)
    if p != p2 {
        log::fatalf("%p != %p from typeAssert", p as unsafe::Pointer, p2 as unsafe::Pointer)
    }
}

function type_assert<T>(v: any) -> T {
    return assert_as<T>(v)
}

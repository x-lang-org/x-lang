// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 77534: compiler crash when >4 fields, but only one nonempty pointer field.

// X 0.0.1 — test/fixedbugs/issue77534.x
module p

export struct T {
    a: struct {},
    b: struct {},
    c: struct {},
    d: struct {},
    e: &byte,
}

function f1(mutable p: &any, t: T) {
    *p = t
}

function f2(mutable p: &any, t: &T) {
    *p = *t
}

function f3(mutable p: &T, x: &T, y: &T, b: boolean) {
    let mutable z = T {}
    if b {
        z = *x
    } else {
        z = *y
    }
    *p = z
}

function f4(i: any) -> T {
    return assert_as<T>(i)
}

export struct Inner {
    a: struct {},
    p: &byte,
}

export struct Outer {
    inner: Inner,
}

function f5(o1: Outer, o2: Outer, c: boolean) -> Outer {
    let mutable i: any = nil
    if c {
        i = o1
    } else {
        i = o2
    }
    return assert_as<Outer>(i)
}

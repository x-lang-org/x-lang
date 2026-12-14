// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis when assigning to indirections.

// X 0.0.1 — test/escape_indir.x
module escape

let mutable sink: any

export struct ConstPtr {
    p: &integer,
    c: ConstPtr2,
    x: &&ConstPtr,
}

export struct ConstPtr2 {
    p: &integer,
    i: integer,
}

function constptr0() {
    let mutable i = 0
    let mutable x = &ConstPtr {}
    x.p = &i
    _ = x
}

function constptr01() -> &ConstPtr {
    let mutable i = 0
    let mutable x = &ConstPtr {}
    x.p = &i
    return x
}

function constptr02() -> ConstPtr {
    let mutable i = 0
    let mutable x = &ConstPtr {}
    x.p = &i
    return *x
}

function constptr03() -> &&ConstPtr {
    let mutable i = 0
    let mutable x = &ConstPtr {}
    x.p = &i
    return &x
}

function constptr1() {
    let mutable i = 0
    let mutable x = &ConstPtr {}
    x.p = &i
    sink = x
}

function constptr2() {
    let mutable i = 0
    let mutable x = &ConstPtr {}
    x.p = &i
    sink = *x
}

function constptr4() -> &ConstPtr {
    let mutable p = &ConstPtr {}
    *p = *(&ConstPtr {})
    return p
}

function constptr5() -> &ConstPtr {
    let mutable p = &ConstPtr {}
    let p1 = &ConstPtr {}
    *p = *p1
    return p
}

// BAD: p should not escape here
function constptr6(p: &ConstPtr) {
    let mutable p1 = &ConstPtr {}
    *p1 = *p
    _ = p1
}

function constptr7() -> &&ConstPtr {
    let mutable p = &ConstPtr {}
    let mutable tmp = ConstPtr2 {}
    let p1 = &tmp
    p.c = *p1
    return &p
}

function constptr8() -> &ConstPtr {
    let mutable p = &ConstPtr {}
    let mutable tmp = ConstPtr2 {}
    p.c = *(&tmp)
    return p
}

function constptr9() -> ConstPtr {
    let mutable p = &ConstPtr {}
    let mutable p1 = ConstPtr2 {}
    let mutable i = 0
    p1.p = &i
    p.c = p1
    return *p
}

function constptr10() -> ConstPtr {
    let mutable x = &ConstPtr {}
    let mutable i = 0
    let mutable p: &ConstPtr = nil
    p = &ConstPtr { p: &i, x: &x }
    let mutable pp: &&ConstPtr = nil
    pp = &p
    return **pp
}

function constptr11() -> &ConstPtr {
    let mutable i = 0
    let mutable p = &ConstPtr {}
    let mutable p1 = &ConstPtr {}
    p1.p = &i
    *p = *p1
    return p
}

function foo(p: &&integer) {
    let mutable i = 0
    let mutable y = p
    *y = &i
}

function foo1(mutable p: &integer) {
    let mutable i = 0
    let mutable y = &p
    *y = &i
}

function foo2() {
    struct Z {
        f: &&integer,
    }
    let mutable x = &integer::zero()
    sink = &x
    let mutable z = Z {}
    z.f = &x
    let mutable p = z.f
    let mutable i = 0
    *p = &i
}

let mutable global: &byte

function f() {
    let mutable x: byte = 0
    global = &(*(&x))
}

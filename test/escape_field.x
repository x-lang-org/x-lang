// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis with respect to field assignments.

// X 0.0.1 — test/escape_field.x
module escape

let mutable sink: any

export struct X {
    p1: &integer,
    p2: &integer,
    a: [&integer; 2],
}

export struct Y {
    x: X,
}

function field0() {
    let mutable i = 0
    let mutable x = X {}
    x.p1 = &i
    sink = x.p1
}

function field1() {
    let mutable i = 0
    let mutable x = X {}
    x.p1 = &i
    sink = x.p2
}

function field3() {
    let mutable i = 0
    let mutable x = X {}
    x.p1 = &i
    sink = x
}

function field4() {
    let mutable i = 0
    let mutable y = Y {}
    y.x.p1 = &i
    let x = y.x
    sink = x
}

function field5() {
    let mutable i = 0
    let mutable x = X {}
    x.a[0] = &i
    sink = x.a[1]
}

// BAD: we are not leaking param x, only x.p2
function field6(x: &X) {
    sink = x.p2
}

function field6a() {
    let mutable i = 0
    let mutable x = X {}
    x.p1 = &i
    field6(&x)
}

function field7() {
    let mutable i = 0
    let mutable y = Y {}
    y.x.p1 = &i
    let x = y.x
    let mutable y1 = Y {}
    y1.x = x
    _ = y1.x.p1
}

function field8() {
    let mutable i = 0
    let mutable y = Y {}
    y.x.p1 = &i
    let x = y.x
    let mutable y1 = Y {}
    y1.x = x
    sink = y1.x.p1
}

function field9() {
    let mutable i = 0
    let mutable y = Y {}
    y.x.p1 = &i
    let x = y.x
    let mutable y1 = Y {}
    y1.x = x
    sink = y1.x
}

function field10() {
    let mutable i = 0
    let mutable y = Y {}
    y.x.p1 = &i
    let x = y.x
    let mutable y1 = Y {}
    y1.x = x
    sink = y1.x.p2
}

function field11() {
    let mutable i = 0
    let x = X { p1: &i }
    sink = x.p1
}

function field12() {
    let mutable i = 0
    let x = X { p1: &i }
    sink = x.p2
}

function field13() {
    let mutable i = 0
    let x = &X { p1: &i }
    sink = x.p1
}

function field14() {
    let mutable i = 0
    let x = &X { p1: &i }
    sink = x.p2
}

function field15() {
    let mutable i = 0
    let x = &X { p1: &i }
    sink = x
}

function field16() {
    let mutable i = 0
    let mutable x = X {}
    x.p1 = &i
    let iface: any = x
    let x1 = assert_as<X>(iface)
    sink = x1.p2
}

function field17() {
    let mutable i = 0
    let mutable x = X {}
    x.p1 = &i
    let iface: any = x
    let x1 = assert_as<X>(iface)
    sink = x1.p1
}

function field18() {
    let mutable i = 0
    let mutable x = X {}
    x.p1 = &i
    let iface: any = x
    let (y, _) = try_as<Y>(iface)
    sink = y
}

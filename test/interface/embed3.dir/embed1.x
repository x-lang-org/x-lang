// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/interface/embed3.dir/embed1.x
module main

export struct X1 {}

export function (X1).foo() {
}

export struct X2 {}

function (X2).foo() {
}

export struct X3 {}

function (X3).foo(_: integer) {
}

export struct X4 {
    export m1: M1,
}

export struct X5 {
    export m1: M1,
}

function (X5).foo(_: integer) {
}

export struct X6 {
    export m2: M2,
}

export struct X7 {
    export m2: M2,
}

function (X7).foo() {
}

export struct X8 {
    export m2: M2,
}

function (X8).foo(_: integer) {
}

function main() {
    let i1: any = X1 {}
    check(function() {
        _ = assert_as<I1>(i1)
    }, "interface conversion: main.X1 is not p.I1: missing method Foo")
    let i2: any = X2 {}
    check(function() {
        _ = assert_as<I2>(i2)
    }, "interface conversion: main.X2 is not p.I2: missing method foo")
    let i3: any = X3 {}
    check(function() {
        _ = assert_as<I2>(i3)
    }, "interface conversion: main.X3 is not p.I2: missing method foo")
    let i4: any = X4 {}
    check(function() {
        _ = assert_as<I2>(i4)
    }, "interface conversion: main.X4 is not p.I2: missing method foo")
    let i5: any = X5 {}
    check(function() {
        _ = assert_as<I2>(i5)
    }, "interface conversion: main.X5 is not p.I2: missing method foo")
    let i6: any = X6 {}
    check(function() {
        _ = assert_as<I2>(i6)
    }, "")
    let i7: any = X7 {}
    check(function() {
        _ = assert_as<I2>(i7)
    }, "")
    let i8: any = X8 {}
    check(function() {
        _ = assert_as<I2>(i8)
    }, "")
}

function check(f: () -> unit, msg: string) {
    defer function() {
        let v = recover()
        if v == nil {
            if msg == "" {
                return
            }
            panic("did not panic")
        }
        let got = (assert_as<Error>(v)).error()
        if msg != got {
            panic("want '" + msg + "', got '" + got + "'")
        }
    }()
    f()
}

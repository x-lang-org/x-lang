// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue41736.x
module p

export struct I {
    x_field: int64,
}

export struct F {
    x_field: float,
}

export struct C {
    x_field: &complex64,
}

export struct D {
    x_field: complex32,
}

export type A = [&complex64; 1]

//x:noinline
export function (i: I).x() -> C {
    let mutable cx = complex(0, i.x_field as float)
    return C { x_field: &cx }
}

//x:noinline
export function (f: F).x() -> C {
    let mutable cx = complex(f.x_field, 0)
    return C { x_field: &cx }
}

//x:noinline
export function (c: C).x() -> C {
    let mutable cx = complex((*c.x_field).imag(), (*c.x_field).real())
    return C { x_field: &cx }
}

//x:noinline
export function (d: D).x() -> C {
    let mutable cx = complex(d.x_field.imag() as float, -(d.x_field.real() as float))
    return C { x_field: &cx }
}

//x:noinline
export function (a: A).x() -> C {
    let mutable cx = complex(-((*a[0]).imag() as float), (*a[0]).real() as float)
    return C { x_field: &cx }
}

//x:noinline
function (i: I).id() -> I {
    return i
}

//x:noinline
function (f: F).id() -> F {
    return f
}

//x:noinline
function (c: C).id() -> C {
    return c
}

//x:noinline
function (d: D).id() -> D {
    return d
}

//x:noinline
function (a: A).id() -> A {
    return a
}

export interface T {
    function x() -> C
}

export function g(x: [T]) -> [T] {
    let mutable y: [T] = nil
    for a in x {
        let mutable v: T = nil
        when a is {
            I as u => {
                v = u.id()
            }
            F as u => {
                v = u.id()
            }
            C as u => {
                v = u.id()
            }
            D as u => {
                v = u.id()
            }
            A as u => {
                v = u.id()
            }
        }
        y = y.appending(v)
    }
    return y
}

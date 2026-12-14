// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that method expressions with a derived receiver type and
// promoted methods work correctly.

// X 0.0.1 — test/typeparam/mdempsky/20.x
module main

function main() {
    f<integer>()
    f<string>()
}

export function f<X>() {
    call(T<X>::m, T<X>::n)
}

function call<X>(fns: [(T<X>) -> integer]...) {
    for (want, fn) in fns {
        {
            let have = fn(T<X> {})
            if have != want {
                println("FAIL:", have, "!=", want)
            }
        }
    }
}

export struct T<X> {
    export e1: E1,
    export e2: &E2<&X>,
}

export function (self_recv: T<X>).m() -> integer {
    return self_recv.e1.m()
}

export function (self_recv: T<X>).n() -> integer {
    return self_recv.e2.n()
}

export struct E1 {}

export struct E2<_> {}

export function (E1).m() -> integer {
    return 0
}

export function (&E2<_>).n() -> integer {
    return 1
}

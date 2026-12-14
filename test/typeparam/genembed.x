// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test wrappers/interfaces for generic type embedding another generic type.

// X 0.0.1 — test/typeparam/genembed.x
module main

import fmt

export struct A<T> {
    export b: B<T>,
}

function (self_recv: &A<T>).get() -> T {
    return self_recv.b.get()
}

export struct B<T> {
    val: T,
}

function (b: &B<T>).get() -> T {
    return b.val
}

interface Getter<T> {
    private function get() -> T
}

//x:noinline
function do_get<T>(i: Getter<T>) -> T {
    return i.get()
}

//x:noline
function do_get2<T>(i: any) -> T {
    let i2 = assert_as<Getter<T>>(i)
    return i2.get()
}

function main() {
    let mutable a = A<integer> { b: B<integer> { val: 3 } }
    let i: Getter<integer> = &a
    {
        let got = do_get(i)
        let want = 3
        if got != want {
            panic(fmt::sprintf("got %v, want %v", got, want))
        }
    }
    let mutable as = A<string> { b: B<string> { val: "abc" } }
    {
        let got = do_get2<string>(&as)
        let want = "abc"
        if got != want {
            panic(fmt::sprintf("got %v, want %v", got, want))
        }
    }
}

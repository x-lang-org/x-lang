// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/value.x
module main

import fmt

struct Value<T> {
    val: T,
}

function get<T>(v: &Value<T>) -> T {
    return v.val
}

function set<T>(mutable v: &Value<T>, val: T) {
    v.val = val
}

function (mutable v: &Value<T>).set(val: T) {
    v.val = val
}

function (v: &Value<T>).get() -> T {
    return v.val
}

function main() {
    let mutable v1 = Value<integer> {}
    set(&v1, 1)
    {
        let got = get(&v1)
        let want = 1
        if got != want {
            panic(fmt::sprintf("get() == %d, want %d", got, want))
        }
    }
    v1.set(2)
    {
        let got = v1.get()
        let want = 2
        if got != want {
            panic(fmt::sprintf("get() == %d, want %d", got, want))
        }
    }
    let mutable v1p = &Value<integer> {}
    set(v1p, 3)
    {
        let got = get(v1p)
        let want = 3
        if got != want {
            panic(fmt::sprintf("get() == %d, want %d", got, want))
        }
    }
    v1p.set(4)
    {
        let got = v1p.get()
        let want = 4
        if got != want {
            panic(fmt::sprintf("get() == %d, want %d", got, want))
        }
    }
    let mutable v2 = Value<string> {}
    set(&v2, "a")
    {
        let got = get(&v2)
        let want = "a"
        if got != want {
            panic(fmt::sprintf("get() == %q, want %q", got, want))
        }
    }
    v2.set("b")
    {
        let got = get(&v2)
        let want = "b"
        if got != want {
            panic(fmt::sprintf("get() == %q, want %q", got, want))
        }
    }
    let mutable v2p = &Value<string> {}
    set(v2p, "c")
    {
        let got = get(v2p)
        let want = "c"
        if got != want {
            panic(fmt::sprintf("get() == %d, want %d", got, want))
        }
    }
    v2p.set("d")
    {
        let got = v2p.get()
        let want = "d"
        if got != want {
            panic(fmt::sprintf("get() == %d, want %d", got, want))
        }
    }
}

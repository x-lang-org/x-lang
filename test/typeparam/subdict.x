// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test cases where a main dictionary is needed inside a generic function/method, because
// we are calling a method on a fully-instantiated type or a fully-instantiated function.
// (probably not common situations, of course)

// X 0.0.1 — test/typeparam/subdict.x
module main

import fmt

export type C = Comparable

struct Value<T: C> {
    val: T,
}

function (v: &Value<T>).test(def: T) -> boolean {
    return v.val == def
}

function (mutable v: &Value<T>).get(def: T) -> T {
    let mutable c = Value<integer> {}
    if c.test(32) {
        return def
    } else if v.test(def) {
        return def
    } else {
        return v.val
    }
}

function main() {
    let mutable s = Value<string> {}
    {
        let got = s.get("ab")
        let want = ""
        if got != want {
            panic(fmt::sprintf("get() == %d, want %d", got, want))
        }
    }
}

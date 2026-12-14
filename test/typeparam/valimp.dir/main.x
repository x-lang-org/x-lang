// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/valimp.dir/main.x
module main

import "./a"
import fmt

function main() {
    let mutable v1: a::Value<integer> = any::zero()
    a::set(&v1, 1)
    {
        let got = a::get(&v1)
        let want = 1
        if got != want {
            panic(fmt::sprintf("Get() == %d, want %d", got, want))
        }
    }
    v1.set(2)
    {
        let got = v1.get()
        let want = 2
        if got != want {
            panic(fmt::sprintf("Get() == %d, want %d", got, want))
        }
    }
    let v1p = &a::Value<integer>::zero()
    a::set(v1p, 3)
    {
        let got = a::get(v1p)
        let want = 3
        if got != want {
            panic(fmt::sprintf("Get() == %d, want %d", got, want))
        }
    }
    v1p.set(4)
    {
        let got = v1p.get()
        let want = 4
        if got != want {
            panic(fmt::sprintf("Get() == %d, want %d", got, want))
        }
    }
    let mutable v2: a::Value<string> = any::zero()
    a::set(&v2, "a")
    {
        let got = a::get(&v2)
        let want = "a"
        if got != want {
            panic(fmt::sprintf("Get() == %q, want %q", got, want))
        }
    }
    v2.set("b")
    {
        let got = a::get(&v2)
        let want = "b"
        if got != want {
            panic(fmt::sprintf("Get() == %q, want %q", got, want))
        }
    }
    let v2p = &a::Value<string>::zero()
    a::set(v2p, "c")
    {
        let got = a::get(v2p)
        let want = "c"
        if got != want {
            panic(fmt::sprintf("Get() == %d, want %d", got, want))
        }
    }
    v2p.set("d")
    {
        let got = v2p.get()
        let want = "d"
        if got != want {
            panic(fmt::sprintf("Get() == %d, want %d", got, want))
        }
    }
}

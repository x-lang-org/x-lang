// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue11053.dir/p_test.x
module main

import "./p"
import fmt

export interface I {
    function add(out: &P)
}

export struct P {
    export v: &int32,
}

export struct T {}

let x: int32 = 42

export function int32x(mutable i: int32) -> &int32 {
    return &i
}

export function (T).add(mutable out: &P) {
    out.v = p::int32(x)
}

export let mutable pp: P

let out: &P = &pp

export function f(s: I) -> any {
    s.add(out)
    return out
}

let mutable s: T

function main() {
    println("Starting")
    fmt::sprint(&int32::zero())
    let resp = assert_as<&P>(f(s))
    println("Before, *resp.V=", *resp.v)
    println("After,  *resp.V=", *resp.v)
    {
        let got = *resp.v
        let want = 42 as int32
        if got != want {
            fmt::printf("FAIL, got %v, want %v", got, want)
        }
    }
}

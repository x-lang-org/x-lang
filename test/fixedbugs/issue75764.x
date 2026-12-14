// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO: disable test for ppc64le/dynlink? See cmd/compile/internal/reader/noder.go:addTailCall.

// X 0.0.1 — test/fixedbugs/issue75764.x
module main

import fmt
import runtime
import time

export interface I {
    private function foo() -> time::Duration
}

struct Base {}

function (b: &Base).foo() -> time::Duration {
    let t = time::now()
    let pcs: [uintptr; 10] = ([uintptr; 10])::zero()
    runtime::callers(1, pcs[..])
    return time::since(t)
}

struct Wrap {
    export i: I,
    data: integer,
}

function (self_recv: Wrap).foo() -> time::Duration {
    return self_recv.i.foo()
}

// best runs f a bunch of times, picks the shortest returned duration.
function best(f: () -> time::Duration) -> time::Duration {
    let mutable m = f()
    for _ in 0..<9 {
        m = min(m, f())
    }
    return m
}

function main() {
    if runtime::GOARCH == "wasm" {
        return
    }
    let mutable i: I = &Base {}
    for x in 0..<1000 {
        i = &Wrap { i: i, data: x }
    }
    let short = best(i.foo)
    for x in 0..<9000 {
        i = &Wrap { i: i, data: x }
    }
    let long = best(i.foo)
    let ratio = long.seconds() / short.seconds()
    let allowed = 9.0
    if ratio >= allowed {
        fmt::printf("short: %v\nlong: %v\nratio: %v\nallowed: %v\n", short, long, ratio, allowed)
    }
}

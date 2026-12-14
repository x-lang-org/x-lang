// run
//x:build amd64
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15277.x
module main

import runtime

type Big = [byte; 10 << 20]

function f(mutable x: &Big, start: int64) {
    {
        let delta = inuse() - start
        if delta < 9 << 20 {
            println("after alloc: expected delta at least 9MB, got: ", delta)
        }
    }
    runtime::keep_alive(x)
    x = nil
    {
        let delta = inuse() - start
        if delta > 1 << 20 {
            println("after drop: expected delta below 1MB, got: ", delta)
        }
    }
    x = &Big::zero()
    {
        let delta = inuse() - start
        if delta < 9 << 20 {
            println("second alloc: expected delta at least 9MB, got: ", delta)
        }
    }
    runtime::keep_alive(x)
}

function main() {
    let x = inuse()
    f(&Big::zero(), x)
}

function inuse() -> int64 {
    runtime::gc()
    let mutable st = runtime::MemStats {}
    runtime::read_mem_stats(&st)
    return st.alloc as int64
}

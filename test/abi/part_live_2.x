// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// A test for partial liveness / partial spilling / compiler-induced GC failure

// X 0.0.1 — test/abi/part_live_2.x
module main

import runtime
import unsafe

//x:registerparams
export function f(mutable s: [integer]) {
    for (i, x) in s {
        g(i, x)
    }
    gc()
    h(&s[0])
    g(s.length(), s.capacity())
    gc()
}

//x:noinline
//x:registerparams
export function g(_: integer, _: integer) {
}

//x:noinline
//x:registerparams
export function h(_: &integer) {
}

//x:registerparams
export function gc() {
    runtime::gc()
    runtime::gc()
}

function main() {
    let mutable s = ([integer])::with_length(3)
    escape(s)
    let p = (((&s[2]) as unsafe::Pointer as uintptr) + 42) as integer
    poison(([integer; 3]) { p, p, p })
    f(s)
}

//x:noinline
//x:registerparams
function poison(_: [integer; 3]) {
}

//x:noinline
//x:registerparams
function escape(s: [integer]) {
    g_inner = s
}

let mutable g_inner: [integer]

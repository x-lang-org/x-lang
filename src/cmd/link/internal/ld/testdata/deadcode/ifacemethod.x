// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that a method of a reachable type is not necessarily
// live even if it matches an interface method, as long as
// the type is never converted to an interface.

module main

export interface I {
    function m()
}

export type T = integer

export function (mutable self_recv: T).m_3() {
    println("XXX")
}

let mutable p: &T

let mutable e: any

function main() {
    p = new(T)
    assert_as<I>(e).m()
}

export function unused() {
    let mutable i: I = (0 as T)
    i.m()
}

export let unused2: any = (1 as T)

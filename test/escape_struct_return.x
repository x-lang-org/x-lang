// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for function parameters.

// X 0.0.1 — test/escape_struct_return.x
module foo

export let mutable ssink: &string

export struct U {
    sp: &string,
    spp: &&string,
}

export function a(sp: &string, spp: &&string) -> U {
    return U { sp: sp, spp: spp }
}

export function b(spp: &&string) -> U {
    return U { sp: *spp, spp: spp }
}

function t_a1() {
    let mutable s = "cat"
    let mutable sp = &s
    let spp = &sp
    let u = a(sp, spp)
    _ = u
    println(s)
}

function t_a2() {
    let mutable s = "cat"
    let mutable sp = &s
    let spp = &sp
    let u = a(sp, spp)
    println(*u.sp)
}

function t_a3() {
    let mutable s = "cat"
    let mutable sp = &s
    let spp = &sp
    let u = a(sp, spp)
    println(**u.spp)
}

function t_b1() {
    let mutable s = "cat"
    let mutable sp = &s
    let spp = &sp
    let u = b(spp)
    _ = u
    println(s)
}

function t_b2() {
    let mutable s = "cat"
    let mutable sp = &s
    let spp = &sp
    let u = b(spp)
    println(*u.sp)
}

function t_b3() {
    let mutable s = "cat"
    let mutable sp = &s
    let spp = &sp
    let u = b(spp)
    println(**u.spp)
}

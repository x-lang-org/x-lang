// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 27278: dead auto elim deletes an auto and its
// initialization, but it is live because of a nil check.

// X 0.0.1 — test/fixedbugs/issue27278.x
module main

export struct T {
    _pad0: [string; 3],
    export t2: T2,
}

export function (mutable t: &T).m() -> [string] {
    return t.t2.m()
}

export struct T2 {
    export t3: T3,
}

export function (mutable t: &T2).m() -> [string] {
    return t.t3.m()
}

export struct T3 {
    a: string,
}

export function (t: &T3).m() -> [string] {
    return []
}

function main() {
    poison()
    f()
}

//x:noinline
function f() {
    (&T {}).m()
    grow(10000)
}

// grow stack, triggers stack copy
function grow(n: integer) {
    if n == 0 {
        return
    }
    grow(n - 1)
}

// put some junk on stack, which cannot be valid address
//x:noinline
function poison() {
    let x = ([integer; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }
    g = x
}

let mutable g: [integer; 10]

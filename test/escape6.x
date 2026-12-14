// errorcheck -0 -m -l
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests for escaping variable-sized allocations.
// In particular, we need to make sure things assigned into
// variable-sized allocations escape even when the variable-sized
// allocations themselves don't escape.

// X 0.0.1 — test/escape6.x
module foo

export type T = string

function f1(n: integer, v: T) {
    let mutable s = ([T])::with_length(n)
    s[0] = v
    g(s)
}

function f2(n: integer, v: T) {
    let mutable s = ([T])::with_length(n)
    let mutable p = &s[0]
    *p = v
    g(s)
}

function f3(n: integer, v: T) {
    let s = ([T])::with_length(n)
    let mutable t = s as &[T; 4]
    t[0] = v
    g(s)
}

// TODO: imprecise: this does not need to leak v.
function f4(v: T) {
    let mutable s = ([T])::with_length(4)
    s[0] = v
    g(s)
}

// TODO: imprecise: this does not need to leak v.
function f5(v: T) {
    let b: [T; 4] = ([T; 4])::zero()
    let mutable s = b[..]
    s[0] = v
    g(s)
}

function f6(v: T) {
    let mutable b: [T; 4] = ([T; 4])::zero()
    let s = b[..]
    b[0] = v
    g(s)
}

function g(s: [T]) {
}

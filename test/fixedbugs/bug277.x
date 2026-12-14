// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test cases for conversion syntax.

// X 0.0.1 — test/fixedbugs/bug277.x
module main

export type A = [integer; 3]

export struct S {
    x: integer,
}

export type P = &S

export type F = (integer) -> integer

export interface I {
    private function m(x: integer) -> integer
}

export type L = [integer]

export type M = {string: integer}

export type C = Channel<integer>

function (s: S).m(x: integer) -> integer {
    return x
}

let a: A = ([integer; 3]) { 1, 2, 3 }

let s: S = struct { x: integer } { x: 0 }

let p: P = &s

let f: F = function(x: integer) -> integer {
    return x
}

let i: I = s

let l: L = nil as [integer]

let m: M = { "foo": 0 }

let c: C = Channel<integer>::new()

function main() {
    a = a as A
    a = a as [integer; 3]
    s = s as struct { x: integer }
    p = p as &S
    f = f as (integer) -> integer
    i = s as interface { private function m(x: integer) -> integer }
    i = s as interface { private function m(x: integer) -> integer }
    l = l as [integer]
    m = m as {string: integer}
    c = c as Channel<integer>
    _ = c as Channel<integer>
    _ = (c as Channel<integer>).receive()
    _ = (c as Channel<integer>).receive()
}

// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug190.x
module main

export struct S {
    p: &S,
    s: [S],
    m: {integer: S},
    c: Channel<S>,
    i: interface { private function f(_: S) },
    f: (S) -> S,
}

function main() {
    let mutable s = S {}
    s.p = &s
    s.s = ([S])::with_length(1)
    s.s[0] = s
    s.m[0] = s
    s.c.send(s)
    s.i.f(s)
}

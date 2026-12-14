// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug130.x
module main

import os

export interface I {
    private function send(_: Channel<integer>)
}

export struct S {
    v: integer,
}

function (p: &S).send(c: Channel<integer>) {
    c.send(p.v)
}

function main() {
    let mutable s = S { v: 0 }
    let i: I = &s
    let c = Channel<integer>::new()
    concurrently { i.send(c) }
    os::exit(c.receive())
}

// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug090.x
module main

const C3DIV2 = 3 / 2

const F3DIV2 = 3. / 2.

function assert(t: boolean, s: string) {
    if not t {
        panic(s)
    }
}

function main() {
    let mutable i: integer = 0
    let mutable f: float = 0.0
    assert(C3DIV2 == 1, "3/2")
    assert(F3DIV2 == 1.5, "3/2")
    i = C3DIV2
    assert(i == C3DIV2, "i == c3div2")
    f = C3DIV2
    assert(f == C3DIV2, "f == c3div2")
    f = F3DIV2
    assert(f == F3DIV2, "f == f3div2")
    i = F3DIV2
    assert(i == C3DIV2, "i == c3div2 from f3div2")
    assert(i != F3DIV2, "i != f3div2")
    const G: float = 1.0
    i = G
    const H: float = 3.14
    i = H
    i = H as integer
}

// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8620. Used to fail with -race.

// X 0.0.1 — test/fixedbugs/issue8620.x
module main

function min(a: integer, b: integer) -> integer {
    if a < b {
        return a
    }
    return b
}

function test(s1: [struct {}], s2: [struct {}]) {
    let n = min(s1.length(), s2.length())
    if s1.copy_from(s2) != n {
        panic("bad copy result")
    }
}

function main() {
    let b: [struct {}; 100] = ([struct {}; 100])::zero()
    test(b[..], b[..])
    test(b[1..], b[..])
    test(b[..], b[2..])
}

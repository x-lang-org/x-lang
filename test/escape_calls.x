// errorcheck -0 -m -l
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for function parameters.
// In this test almost everything is BAD except the simplest cases
// where input directly flows to output.

// X 0.0.1 — test/escape_calls.x
module foo

function f(buf: [byte]) -> [byte] {
    return buf
}

extern function g(_: &byte) -> string

function h(e: integer) {
    let x: [byte; 32] = ([byte; 32])::zero()
    g(&f(x[..])[0])
}

export struct Node {
    s: string,
    left: &Node,
    right: &Node,
}

function walk(mutable np: &&Node) -> integer {
    let mutable n = *np
    let w = n.s.length()
    if n == nil {
        return 0
    }
    let mutable wl = walk(&n.left)
    let mutable wr = walk(&n.right)
    if wl < wr {
        (n.left, n.right) = (n.right, n.left)
        (wl, wr) = (wr, wl)
    }
    *np = n
    return w + wl + wr
}

// Test for bug where func var f used prototype's escape analysis results.
function prototype(xyz: [string]) {
}

function bar() {
    let mutable got: [[string]] = nil
    let mutable f = prototype
    f = function(ss: [string]) {
        got = got.appending(ss)
    }
    let s = "string"
    f([s])
}

function strmin(a: string, b: string, c: string) -> string {
    return min(a, b, c)
}

function strmax(a: string, b: string, c: string) -> string {
    return max(a, b, c)
}

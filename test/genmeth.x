// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that generic methods are assembled correctly.

// X 0.0.1 — test/genmeth.x
module main

import fmt

export type List<E> = [E]

function (l: List<E>).apply<P>(f: (E) -> P) -> List<P> {
    let mutable r = List<P>::with_length(l.length())
    for (i, x) in l {
        r[i] = f(x)
    }
    return r
}

function (l: List<E>).print() -> string {
    let mutable s = ""
    for (i, x) in l {
        if i > 0 {
            s += "->"
        }
        s += fmt::sprint(x)
    }
    return s
}

function main() {
    let mutable l = List<integer>::with_length(3)
    for i in 0..<l.length() {
        l[i] = i
    }
    let f = function(i: integer) -> string {
        return "abc"[i] as string
    }
    {
        let r = l.apply(f).print()
        if r != "a->b->c" {
            panic(fmt::sprintf("got %s, want a->b->c", r))
        }
    }
}

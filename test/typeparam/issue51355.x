// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51355.x
module main

export struct Cache<E: Comparable> {
    adder: ([E]) -> unit,
}

export function new<E: Comparable>() -> &Cache<E> {
    let mutable c = &Cache<E> {}
    c.adder = function(elements: [E]...) {
        for value in elements {
            let value = value
            concurrently { function() {
                println(value)
            }() }
        }
    }
    return c
}

function main() {
    let c = new<string>()
    c.adder("test")
}

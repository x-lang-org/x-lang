// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This code was incorrectly flagged as erroneous by gccgo.

// X 0.0.1 — test/fixedbugs/issue31412a.x
module main

export type Name = string

export type EFunc = (integer) -> integer

export function register(f: EFunc, names: [Name]...) -> integer {
    return f(names.length())
}

export const B: Name = "B"

export function register_it() {
    let n = B + "Duck"
    let d = B + "Goose"
    let f = function(x: integer) -> integer {
        return x + 9
    }
    register(f, n, d)
}

function main() {
    register_it()
}

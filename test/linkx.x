// skip
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the -X facility of the gc linker (6l etc.).
// This test is run by linkx_run.go.

// X 0.0.1 — test/linkx.x
module main

import fmt

let mutable tbd: string

let overwrite: string = "dibs"

let tbdcopy = tbd

let overwritecopy = overwrite

let arraycopy = ([string; 2]) { tbd, overwrite }

let mutable b: boolean

let mutable x: integer

function main() {
    fmt::println(tbd)
    fmt::println(tbdcopy)
    fmt::println(arraycopy[0])
    fmt::println(overwrite)
    fmt::println(overwritecopy)
    fmt::println(arraycopy[1])
    if b or x != 0 {
        panic("b or x overwritten")
    }
}

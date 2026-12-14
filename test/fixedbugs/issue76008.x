// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue76008.x
module main

import runtime

function main() {
    should_panic(function() {
        g = function() {
        } as any == function() {
        } as any
    })
    should_panic(function() {
        g = ({integer: integer})::new() as any == ({integer: integer})::new() as any
    })
    should_panic(function() {
        g = nil as [integer] as any == nil as [integer] as any
    })
}

let mutable g: boolean

function should_panic(f: () -> unit) {
    defer function() {
        let err = recover()
        if err == nil {
            let (_, _, line, _) = runtime::caller(2)
            println("did not panic at line", line + 1)
        }
    }()
    f()
}

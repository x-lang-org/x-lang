// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78303_1.x
module main

let n = 1

//x:noinline
function bug(a: (integer) -> unit) {
    let m = ("x"[..<n].length() as int64) - (1 << 62)
    {
        let mutable i = (-1 << 63) as int64
        let mutable j = 0
        while i < m {
            if j == 2 {
                a(3)
                return
            }
            (i, j) = (i + (1 << 62), j + 1)
        }
    }
    a(2)
}

function main() {
    let mutable r: integer = 0
    let mutable set: boolean = false
    bug(function(x: integer) {
        if set {
            panic("called twice")
        }
        set = true
        r = x
    })
    if not set {
        panic("not called")
    }
    if r != 2 {
        panic("got wrong result")
    }
}

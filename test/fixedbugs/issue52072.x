// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52072.x
module main

export interface I {
    function m()
}

export struct T {
    x: integer,
}

export function (T).m() {
}

let mutable pt: &T

function f() -> integer {
    let mutable r: integer = 0
    defer function() {
        recover()
    }()
    let i: I = pt
    defer i.m()
    r = 1
    return r
}

function main() {
    {
        let got = f()
        if got != 1 {
            panic(got)
        }
    }
}

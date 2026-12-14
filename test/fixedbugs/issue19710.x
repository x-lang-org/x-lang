// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 19710: mishandled defer delete(...)

// X 0.0.1 — test/fixedbugs/issue19710.x
module main

function main() {
    {
        let n = f().length()
        if n != 0 {
            println("got", n, "want 0")
            panic("bad defer delete")
        }
    }
}

function f() -> {integer: boolean} {
    let mutable m = ({integer: boolean})::new()
    {
        let mutable i = 0
        while i < 3 {
            m[i] = true
            defer m.remove(i)
            i += 1
        }
    }
    return m
}

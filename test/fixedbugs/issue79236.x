// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79236.x
module main

//x:noinline
function a1(i: integer) {
    let mutable a: [[integer; 0]; 2] = ([[integer; 0]; 2])::zero()
    a[i] = ([integer; 0])::zero()
}

//x:noinline
function a2(i: integer) -> integer {
    let a: [[integer; 2]; 0] = ([[integer; 2]; 0])::zero()
    return a[i][0]
}

//x:noinline
function a3(i: integer) {
    let mutable a: [[integer; 2]; 0] = ([[integer; 2]; 0])::zero()
    a[i][0] = 1
}

function want_panic(name: string, f: () -> unit) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                return
            }
        }
        panic(name + ": no panic (bug)")
    }()
    f()
}

function main() {
    want_panic("a1", function() {
        a1(5)
    })
    want_panic("a2", function() {
        _ = a2(5)
    })
    want_panic("a3", function() {
        a3(5)
    })
}

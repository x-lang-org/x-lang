// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79197.x
module main

//x:noinline
function a1(i: integer) {
    let mutable a: [struct {}; 1] = ([struct {}; 1])::zero()
    a[i] = struct {}
}

//x:noinline
function a2(i: integer) {
    let mutable a: [[integer; 0]; 1] = ([[integer; 0]; 1])::zero()
    a[i] = ([integer; 0])::zero()
}

//x:noinline
function a3(i: integer) {
    let mutable a: [struct { x: [integer; 0] }; 1] = ([struct { x: [integer; 0] }; 1])::zero()
    a[i] = struct { x: [integer; 0] } {}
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
        a2(5)
    })
    want_panic("a3", function() {
        a3(5)
    })
}

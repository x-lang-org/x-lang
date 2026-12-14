// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue32288.x
module main

export struct T {
    s: [string; 1],
    pad: [uintptr; 16],
}

//x:noinline
function f(t: &integer, p: &integer) -> [T] {
    let mutable res: [T] = nil
    loop {
        let e: &T = nil
        res = res.appending(*e)
    }
}

function main() {
    defer function() {
        use_stack(100)
        recover()
    }()
    junk()
    f(nil, nil)
}

function use_stack(n: integer) {
    if n == 0 {
        return
    }
    use_stack(n - 1)
}

//x:noinline
function junk() -> uintptr {
    let mutable a: [uintptr; 128] = ([uintptr; 128])::zero()
    for i in 0..<a.length() {
        a[i] = 0xaa
    }
    return a[12]
}

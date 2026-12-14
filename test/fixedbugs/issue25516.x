// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure dead write barriers are handled correctly.

// X 0.0.1 — test/fixedbugs/issue25516.x
module main

function f(mutable p: &&integer) {
    let mutable i = 0
    let b: [boolean] = nil
    let mutable s: string = ""
    loop {
        if b[i] {
            let a: [string] = nil
            s = a[s.length()]
            i = 0
        }
        *p = nil
    }
}

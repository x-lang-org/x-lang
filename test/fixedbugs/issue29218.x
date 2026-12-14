// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29218.x
module p

export struct T {
    b: boolean,
    string: string,
}

function f() {
    let mutable b: boolean = false
    let mutable t = T {}
    loop {
        when &t.b is {
            &b => {
                if b {
                }
            }
        }
    }
}

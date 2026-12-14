// compile
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue32454.x
module p

export struct T {
    s: string,
    f: float,
}

function f() {
    let mutable f: float = 0.0
    let mutable st = T {}
    loop {
        when &st.f is {
            &f => {
                f = 1
            }
        }
    }
}

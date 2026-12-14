// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45743.x
module main

function fn() -> (any) -> unit {
    return function(o: any) {
        when o is {
            &integer as v => {
                *v = 1
            }
        }
    }
}

function main() {
    fn()
}

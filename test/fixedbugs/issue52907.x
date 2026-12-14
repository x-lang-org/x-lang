// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52907.x
module main

function f<T: integer>(mutable t: T) {
    loop {
        function() {
            t = function() -> T {
                return t
            }()
        }()
    }
}

function g<T: integer>(g: T) {
    loop {
        _ = function() -> T {
            return function(_: integer) -> T {
                return g
            }(0)
        }()
    }
}

function main() {
    f(0)
    g(0)
}

// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47723.x
module main

function f<_>() -> integer {
    let a: [integer; 1] = ([integer; 1])::zero()
    _ = function() -> integer {
        return function() -> integer {
            return 0
        }()
    }()
    return a[function() -> integer {
        return 0
    }()]
}

function main() {
    f<integer>()
}

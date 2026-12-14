// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure bounds check elision isn't confused with nil check elision.

// X 0.0.1 — test/fixedbugs/issue38496.x
module main

function main() {
    defer function() {
        let err = recover()
        if err == nil {
            panic("failed to check nil ptr")
        }
    }()
    let m: [&integer; 2] = ([&integer; 2])::zero()
    _ = *m[1]
}

// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54959.x
module main

let mutable p: &integer

function main() {
    let mutable i: integer = 0
    p = &i
    function() {
        i += 1
    }()
}

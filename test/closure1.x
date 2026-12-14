// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/closure1.x
module main

function main() {
    let mutable x = 0
    function() {
        x = 1
    }()
    function() {
        if x != 1 {
            panic("x != 1")
        }
    }()
}

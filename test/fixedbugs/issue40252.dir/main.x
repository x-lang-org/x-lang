// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue40252.dir/main.x
module main

import "./a"

function main() {
    defer function() {
        if recover() == nil {
            panic("expected nil pointer dereference")
        }
    }()
    a::call()
}

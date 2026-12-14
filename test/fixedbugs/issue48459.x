// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48459.x
module main

function main() {
    if true {
        return
    }
    defer function() {
        recover()
    }()
}

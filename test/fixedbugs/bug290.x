// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/920

// X 0.0.1 — test/fixedbugs/bug290.x
module main

export struct X {
    x: [X],
}

function main() {
    struct Y {
        x: [Y],
    }
}

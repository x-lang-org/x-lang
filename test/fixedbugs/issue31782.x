// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check static composite literal reports wrong for struct
// field.

// X 0.0.1 — test/fixedbugs/issue31782.x
module main

struct One {
    i: any,
}

struct Two {
    i: any,
    s: [string],
}

function main() {
    let o = One { i: Two { i: 42 }.i }
    println(assert_as<integer>(o.i))
}

// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// check that compiler doesn't stop reading struct def
// after first unknown type.
// Fixes issue 2110.

// X 0.0.1 — test/fixedbugs/bug365.x
module main

export struct S {
    err: Bar,
    export num: integer,
}

function main() {
    let s = S {}
    _ = s.num
}

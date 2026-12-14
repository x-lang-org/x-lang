// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug253.x
module main

export struct S1 {
    i: integer,
}

export struct S2 {
    i: integer,
}

export struct S3 {
    export s1: S1,
    export s2: S2,
}

export struct S4 {
    export s3: S3,
    export s1: S1,
}

function main() {
    let s4 = S4 {}
    if s4.s1.i != 0 {
        panic("fail")
    }
}

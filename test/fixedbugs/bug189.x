// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug189.x
module main

export struct S {
    a: integer,
    b: integer,
}

function main() {
    let s1 = S { a: 7 }
    let s3 = S { a: 7, b: 11 }
    let s2 = S { a: 7 }
    (_, _, _) = (s1, s3, s2)
}

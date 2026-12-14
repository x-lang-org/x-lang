// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4399: 8g would print "gins LEAQ nil *A".

// X 0.0.1 — test/fixedbugs/issue4399.x
module main

export struct A {
    a: integer,
}

function main() {
    println((nil as &A).a)
}

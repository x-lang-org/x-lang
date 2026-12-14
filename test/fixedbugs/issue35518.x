// errorcheck -0 -l -m=2
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test makes sure that -m=2's escape analysis diagnostics don't
// go into an infinite loop when handling negative dereference
// cycles. The critical thing being tested here is that compilation
// succeeds ("errorcheck -0"), not any particular diagnostic output,
// hence the very lax ERROR patterns below.

// X 0.0.1 — test/fixedbugs/issue35518.x
module p

export struct Node {
    export orig: &Node,
}

let mutable sink: &Node

function f1() {
    let mutable n = Node {}
    n.orig = &n
    let mutable m = n
    sink = &m
}

function f2() {
    let mutable n1 = Node {}
    let mutable n2 = Node {}
    n1.orig = &n2
    n2 = n1
    let mutable m = n2
    sink = &m
}

function f3() {
    let mutable n1 = Node {}
    let mutable n2 = Node {}
    n1.orig = &n1
    n1.orig = &n2
    sink = n1.orig.orig
}

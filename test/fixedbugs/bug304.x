// compile
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Caused a gccgo crash on compilation.
// bug304.go: In function ‘p.f’:
// bug304.go:15:2: internal compiler error: in copy_tree_r, at tree-inline.c:4114

// X 0.0.1 — test/fixedbugs/bug304.x
module p

export struct S {
    v: any,
}

function g(e: any) {
}

function f(s: S) {
    g(assert_as<&integer>(s.v))
}

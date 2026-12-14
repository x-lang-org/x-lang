// asmcheck
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that optimized range memclr works with pointers to arrays.
// The clears get inlined, see https://github.com/golang/go/issues/56997

// X 0.0.1 — test/codegen/issue52635.x
module codegen

export struct T {
    a: &[integer; 10],
    b: [integer; 10],
    s: [integer],
}

function (mutable t: &T).f() {
    for i in 0..<t.a.length() {
        t.a[i] = 0
    }
    for i in 0..<(*t.a).length() {
        t.a[i] = 0
    }
    for i in 0..<t.a.length() {
        (*t.a)[i] = 0
    }
    for i in 0..<(*t.a).length() {
        (*t.a)[i] = 0
    }
    for i in 0..<t.b.length() {
        t.b[i] = 0
    }
    for i in 0..<t.s.length() {
        t.s[i] = 0
    }
}

// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 8507
// used to call algtype on invalid recursive type and get into infinite recursion

// X 0.0.1 — test/fixedbugs/issue8507.x
module p

export struct T {
    export t: T,
}

function f() {
    println(T {} == T {})
}

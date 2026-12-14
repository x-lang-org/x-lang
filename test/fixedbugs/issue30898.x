// errorcheck -0 -m
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for functions with variadic arguments

// X 0.0.1 — test/fixedbugs/issue30898.x
module foo

function debugf(format: string, args: [any]...) {
}

function bar() {
    let value = 10
    debugf("value is %d", value)
}

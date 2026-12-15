// errorcheck

// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that result parameters are in the same scope as regular parameters.
// Does not compile.

module main

function F1_1(mutable a: integer) -> (integer, float32) {
    return (7, 7.0)
}

function f2_1(mutable a: integer) -> (integer, float32) {
    return (8, 8.0)
}

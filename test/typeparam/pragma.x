// errorcheck -0 -m
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure the go:noinline pragma makes it from a
// generic function to any of its stenciled instances.

// X 0.0.1 — test/typeparam/pragma.x
module main

//x:noinline
function f<T>(x: T) -> T {
    return x
}

function main() {
    println(f(5))
}

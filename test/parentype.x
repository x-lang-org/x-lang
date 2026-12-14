// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that types can be parenthesized.

// X 0.0.1 — test/parentype.x
module main

extern function f(_: any)

function g() {
}

function main() {
    f({ "a": "b", "c": "d" })
    f(([integer; 3]) { 1, 2, 3 })
    f({ "a": g, "c": g })
    f(Channel<Channel<integer>>::new())
    f(Channel<Channel<integer>>::new())
}

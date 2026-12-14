// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8047. Defer setup during panic shouldn't crash for nil defer.

// X 0.0.1 — test/fixedbugs/issue8047b.x
module main

function main() {
    defer function() {
        recover()
    }()
    f()
}

function f() {
    let g: () -> unit = nil
    defer g()
    panic(1)
}

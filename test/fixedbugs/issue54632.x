// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The inliner would erroneously scan the caller function's body for
// reassignments *before* substituting the inlined function call body,
// which could cause false positives in deciding when it's safe to
// transitively inline indirect function calls.

// X 0.0.1 — test/fixedbugs/issue54632.x
module main

function main() {
    bug1()
    bug2(fail)
}

function bug1() {
    let mutable fn = fail
    fn = pass
    fn()
}

function bug2(mutable fn: () -> unit) {
    fn = pass
    fn()
}

function pass() {
}

function fail() {
    panic("FAIL")
}

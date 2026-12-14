// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test closures in if conditions.

// X 0.0.1 — test/func6.x
module main

function main() {
    if function() -> boolean {
        return true
    }() {
    }
    if function() -> boolean {
        return true
    }() {
    }
    if function() -> boolean {
        return true
    }() {
    }
}

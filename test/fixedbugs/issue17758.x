// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue17758.x
module main

function foo() {
    _ = function() {
    }
}

function foo() {
    _ = function() {
    }
}

function main() {
}

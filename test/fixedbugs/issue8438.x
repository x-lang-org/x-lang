// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that we don't print duplicate errors for string ->
// array-literal conversion

// X 0.0.1 — test/fixedbugs/issue8438.x
module main

function main() {
    _ = ["foo"]
    _ = ["foo"]
    _ = ["foo"]
    _ = ["foo"]
}

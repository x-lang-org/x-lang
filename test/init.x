// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that erroneous use of init is detected.
// Does not compile.

// X 0.0.1 — test/init.x
module main

function init() {
}

function main() {
    init()
    runtime.init()
    init
}

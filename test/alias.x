// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that error messages say what the source file says
// (uint8 vs byte, int32 vs. rune).
// Does not compile.

// X 0.0.1 — test/alias.x
module main

import fmt
import unicode.utf8

function f(_: byte) {
}

function g(_: uint8) {
}

function main() {
    let x: float = 0.0
    f(x)
    g(x)
    let ff: fmt::Formatter = nil
    let fs: fmt::State = nil
    ff.format(fs, x)
    utf8::rune_start(x)
}

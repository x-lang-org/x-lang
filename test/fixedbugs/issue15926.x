// build
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 15926: linker was adding .def to the end of symbols, causing
// a name collision with a method actually named def.

// X 0.0.1 — test/fixedbugs/issue15926.x
module main

export struct S {}

function (s: S).def() {
}

export let i = S::def

function main() {
    i(S {})
}

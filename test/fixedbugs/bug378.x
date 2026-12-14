// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2497

// X 0.0.1 — test/fixedbugs/bug378.x
module main

export struct Header {}

export function (h: Header).method() {
}

function main() {
    type X = Header
    X {}
}

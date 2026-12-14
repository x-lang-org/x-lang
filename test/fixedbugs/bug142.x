// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug142.x
module main

function panic1(s: string) -> boolean {
    panic(s)
}

function main() {
    let mutable x = false and panic1("first") and panic1("second")
    x = x == true and panic1("first") and panic1("second")
}

// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that it is illegal to take the address of a function.
// Does not compile.

// X 0.0.1 — test/func4.x
module main

let mutable notmain: () -> unit

function main() {
    let x = &main
    main = notmain
    _ = x
}

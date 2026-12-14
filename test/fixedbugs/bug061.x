// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug061.x
module main

function main() {
    let mutable s: string = ""
    s = "0000000000000000000000000000000000000000000000000000000000"[0..<7]
    _ = s
}

// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 9634: Structs are incorrectly unpacked when passed as an argument
// to append.

// X 0.0.1 — test/fixedbugs/issue9634.x
module main

function main() {
    let s = struct { t: [integer], u: integer } {}
    _ = s.appending(0)
}

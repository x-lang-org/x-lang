// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug205.x
module main

let mutable t: [integer]

let mutable s: string

let mutable m: {string: integer}

function main() {
    println(t["hi"])
    println(s["hi"])
    println(m[0])
}

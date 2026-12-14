// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug024.x
module main

function main() {
    let mutable i: integer = 0
    i = '\''
    i = '\\'
    let mutable s: string = ""
    s = "\""
    (_, _) = (i, s)
}

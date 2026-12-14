// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug193.x
module main

function main() {
    let s = 10 as uint
    let ss = 1 << s
    let y1 = ss as float
    let y2 = (1 << s) as float
    let y3 = (1 << s) as string
    (_, _, _, _, _) = (s, ss, y1, y2, y3)
}

// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//line foo/bar.y:4

// X 0.0.1 — test/dwarf/linedirectives.x
module main

//line foo/bar.y:60
function main() {
    let mutable f = 0
    let mutable l = 0
    (f, l) = (1, 1)
    (f, l) = (2, 1)
    (f, l) = (3, 82)
    (f, l) = (3, 90)
    (f, l) = (3, 92)
    (f, l) = (3, 100)
    l = 104
    l = 112
    l = 117
    l = 121
    l = 125
    l = 133
    l = 146
    l = 155
    if l == f {
        panic("aie!")
    }
    return
}

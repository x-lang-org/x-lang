// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9691.x
module main

function main() {
    let s = "foo"
    let mutable b = s as [byte]
    let mutable m = ({string: integer})::new()
    for (_range_k, _) in s {
        m[b as string] = _range_k
    }
    b[0] = 'b'
    if m["foo"] != 2 {
        panic("bad")
    }
}

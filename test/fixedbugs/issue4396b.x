// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test _may_ fail on arm, but requires the host to
// trap unaligned loads. This is generally done with
//
// echo "4" > /proc/cpu/alignment

// X 0.0.1 — test/fixedbugs/issue4396b.x
module main

export struct T {
    export u: uint16,
    export v: T2,
}

export struct T2 {
    pad: [byte; 4096],
    export a: byte,
    export b: byte,
}

let s = &T {}

let t = &T {}

function main() {
    let mutable u: &T2 = &s.v
    let v: &T2 = &t.v
    u.b = v.b
}

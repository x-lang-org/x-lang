// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/align.x
module main

// On 32-bit archs, one of the f fields of a [2]T
// will be unaligned (address of 4 mod 8).
// Make sure we can access the f fields successfully,
// particularly for load-add combo instructions
// introduced by CL 102036.
export struct T {
    pad: uint32,
    f: float,
}

//x:noinline
function f(t: &T, u: &T) -> float {
    return 3.0 + t.f + u.f
}

function main() {
    let mutable t = ([T; 2]) { T { pad: 0, f: 1.0 }, T { pad: 0, f: 2.0 } }
    sink = f(&t[0], &t[1])
}

let mutable sink: float

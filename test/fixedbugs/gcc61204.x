// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61204: Making temporaries for zero-sized types caused an ICE in gccgo.
// This is a reduction of a program reported by GoSmith.

// X 0.0.1 — test/fixedbugs/gcc61204.x
module main

function main() {
    type T = [integer; 0]
    let mutable v: T = T::zero()
    (v, _) = (([integer; 0])::zero(), 0)
    _ = v
}

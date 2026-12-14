// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 19137: folding address into load/store causes
// odd offset on ARM64.

// X 0.0.1 — test/fixedbugs/issue19137.x
module p

export struct T {
    p: &integer,
    a: [byte; 2],
    b: [byte; 6],
}

function f(b: [byte; 6]) -> T {
    let x: [integer; 1000] = ([integer; 1000])::zero()
    _ = x
    return T { b: b }
}

// Arg symbol's base address may be not at an aligned offset to
// SP. Folding arg's address into load/store may cause odd offset.
function move(a: [byte; 20], b: [byte; 20]) -> [byte; 20] {
    let x: [integer; 1000] = ([integer; 1000])::zero()
    _ = x
    return b
}

function zero() -> ([byte; 20], [byte; 20]) {
    let x: [integer; 1000] = ([integer; 1000])::zero()
    _ = x
    return (([byte; 20])::zero(), ([byte; 20])::zero())
}

// Issue 21992: unaligned offset between 256 and 504 and handled
// incorrectly.
export struct T2 {
    a: [byte; 257],
    b: [byte; 8],
    c: [byte; 4],
    d: [byte; 2],
}

function f2(mutable x: &T2) {
    x.b = ([byte; 8])::zero()
    x.c = ([byte; 4])::zero()
    x.d = ([byte; 2])::zero()
}

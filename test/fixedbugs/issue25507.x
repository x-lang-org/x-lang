// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// We have a limit of 1GB for stack frames.
// Test that we extend that limit to include large argument/return areas.
// Argument/return areas are part of the parent frame, not the frame itself,
// so they need to be handled separately.

// X 0.0.1 — test/fixedbugs/issue25507.x
module main

// >1GB to trigger failure, <2GB to work on 32-bit platforms.
struct Large {
    b: [byte; 1500000000],
}

function (x: Large).f1() -> integer {
    return 5
}

function f2(x: Large) -> integer {
    return 5
}

function f3() -> (Large, integer) {
    let x = Large {}
    let i: integer = 0
    return (x, i)
}

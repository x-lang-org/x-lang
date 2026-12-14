// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue50190.x
module main

export alias Int = integer

export alias A = struct { int: integer }

export alias B = struct { export int: Int }

function main() {
    let mutable x: any = A {}
    let mutable y: any = B {}
    if x == y {
        panic("FAIL")
    }
    {
        alias C = int32
        x = struct { export c: C } {}
    }
    {
        alias C = uint32
        y = struct { export c: C } {}
    }
    if x == y {
        panic("FAIL")
    }
}

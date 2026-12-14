// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Caused a gofrontend crash.
//x:build gccgo

// X 0.0.1 — test/fixedbugs/bug515.x
module p

//x:notinheap
export struct S1 {}

export struct S2 {
    r: interface { function read(_: [byte]) -> (integer, Error) },
    s1: [byte],
    s2: [byte],
    p: &S1,
    n: uintptr,
}

export let v: any = S2 {}

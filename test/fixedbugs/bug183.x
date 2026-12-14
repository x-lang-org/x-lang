// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug183.x
module main

export type T = integer

function f() {
    let mutable x = struct { export t: T } {}
    let y = struct { export t: T } {}
    x = y
    _ = x
}

export struct T1 {
    export t: T,
}

export struct T2 {
    export t: T,
}

function g() {
    let mutable x = T1 {}
    let y = T2 {}
    x = y
    _ = x
}

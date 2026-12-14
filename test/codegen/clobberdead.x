// asmcheck -gcflags=-clobberdead
//x:build amd64 || arm64
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/clobberdead.x
module codegen

export type T = [&integer; 2]

let mutable p1: T

let mutable p2: T

let mutable p3: T

export function f() {
    let x = p1
    let y = p2
    let mutable z = p3
    addr_taken(&z)
    use(x)
    use(y)
}

//x:noinline
function use(_: T) {
}

//x:noinline
function addr_taken(_: &T) {
}

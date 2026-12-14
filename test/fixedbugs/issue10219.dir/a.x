// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue10219.dir/a.x
module a

struct M {
    export s: string,
}

let g = struct { export m: M, export p: string } { m: M { s: "a" }, p: "" }

export struct S {}

export function (s: &S).m(p: string) {
    let mutable r = g
    r.p = p
}

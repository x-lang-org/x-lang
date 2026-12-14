// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file

// X 0.0.1 — test/fixedbugs/bug367.dir/prog.x
module main

import "./p"

export struct T {
    export s: &p::S,
}

export interface I {
    private function get()
}

function main() {
    let t = T {}
    p::f(t)
    let x: any = t
    let (_, mutable ok) = try_as<I>(x)
    if ok {
        panic("should not satisfy main.I")
    }
    (_, ok) = try_as<p::I>(x)
    if not ok {
        panic("should satisfy p.I")
    }
}

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19548.dir/b.x
module main

import "./a"

export interface Value {
    // satisfies: a::Stringer
    function addr() -> &a::Mode
}

let mutable global: a::Mode

function f() -> integer {
    let mutable v: Value = nil
    v = &global
    return v.string()[0] as integer
}

function main() {
    f()
}

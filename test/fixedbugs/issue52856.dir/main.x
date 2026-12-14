// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52856.dir/main.x
module main

import "./a"

export function f() -> any {
    return struct { int: integer } { int: 0 }
}

function main() {
    let (_, ok1) = try_as<struct { int: integer }>(f())
    let (_, ok2) = try_as<struct { int: integer }>(a::f())
    if not ok1 or ok2 {
        panic(0)
    }
}

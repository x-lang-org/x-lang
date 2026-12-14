// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue65957.dir/main.x
module main

import "./a"
import reflect

let s: [character] = [0, 1, 2, 3]

function main() {
    let mutable m = ({any: integer})::new()
    let k = reflect::new(reflect::array_of(4, reflect::type_of(0 as int32))).elem().interface()
    m[k] = 1
    a::f()
}

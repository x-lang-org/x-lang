// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48357.x
module main

import reflect

export type T = [byte; 129]

function main() {
    let m = ({string: T})::new()
    let v = reflect::value_of(m)
    v.set_map_index(reflect::value_of("a"), reflect::value_of(T::zero()))
    g = m["a"]
}

let mutable g: T

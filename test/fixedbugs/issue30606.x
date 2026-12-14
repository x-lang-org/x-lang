// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30606.x
module main

import reflect

function main() {
}

function typ(x: any) -> reflect::Type {
    return reflect::value_of(x).type()
}

let x = reflect::new(reflect::struct_of([reflect::StructField { name: "F5", type: reflect::struct_of([reflect::StructField { name: "F4", type: reflect::array_of(5462, reflect::slice_of(typ(0 as uint64))) }]) }]))

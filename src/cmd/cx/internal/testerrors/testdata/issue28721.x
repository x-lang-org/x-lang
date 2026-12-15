// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// cx should reject the use of mangled C names.

module main

import "C" as c

export type B = Ctype_struct_a

let mutable a: Ctype_struct_a

export struct A {
    a: &Ctype_struct_a,
}

let mutable not_exist: Ctype_NotExist

function main() {
    cfunc_fn()
}

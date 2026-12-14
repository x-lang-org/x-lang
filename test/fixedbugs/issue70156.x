// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue70156.x
module main

import reflect

function main() {
    let pi = &any::zero()
    let v = reflect::value_of(pi).elem()
    if v.kind() != reflect::INTERFACE {
        panic(0)
    }
    if (v.kind() == reflect::PTR or v.kind() == reflect::INTERFACE) and v.is_nil() {
        return
    }
    panic(1)
}

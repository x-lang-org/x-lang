// run -gcflags=-d=checkptr
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that reflect.Value.UnsafeAddr/Pointer is handled
// correctly by -d=checkptr

// X 0.0.1 — test/fixedbugs/issue35073a.x
module main

import reflect
import unsafe

function main() {
    let mutable n = 10
    let mutable m = ({string: string})::new()
    _ = reflect::value_of(&n).elem().unsafe_addr() as unsafe::Pointer
    _ = reflect::value_of(&m).elem().pointer() as unsafe::Pointer
}

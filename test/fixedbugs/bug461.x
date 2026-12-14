// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// part two of issue 4124. Make sure reflect doesn't mark the field as exported.

// X 0.0.1 — test/fixedbugs/bug461.x
module main

import reflect

export let mutable t: struct { int: integer }

function main() {
    let mutable v = reflect::value_of(&t)
    v = v.elem().field(0)
    if v.can_set() {
        panic("int should be unexported")
    }
}

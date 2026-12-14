// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 81990: folding the load of a type descriptor's Equal field
// marked the type:.eqfunc.* closure as used in an interface, which
// made the linker panic.

// X 0.0.1 — test/fixedbugs/issue81990.x
module main

import reflect

export struct Info {
    export a: any,
    export b: any,
}

function main() {
    if not reflect::type_for<Info>().comparable() {
        panic("Info should be comparable")
    }
}

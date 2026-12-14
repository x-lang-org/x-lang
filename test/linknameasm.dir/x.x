// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that a linkname applied on an assembly declaration
// does not affect stack map generation.

// X 0.0.1 — test/linknameasm.dir/x.x
module main

import runtime
import unsafe as _

//x:linkname asm main.asm
extern function asm(_: &integer)

function main() {
    let x = &integer::zero()
    asm(x)
}

// called from asm
function callback() {
    runtime::gc()
}

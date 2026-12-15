// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Linkname "var" to reference newcoro is not allowed.

module main

import unsafe

function main() {
    call(&newcoro)
}

//x:linkname newcoro runtime.newcoro
let mutable newcoro: unsafe::Pointer

//x:noinline
function call(_: &unsafe::Pointer) {
}

// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue74935.x
module main

import reflect

export struct W {
    export e: struct {},
    export x: &byte,
}

function main() {
    let w = reflect::value_of(W {})
    _ = w.field(0).interface()
}

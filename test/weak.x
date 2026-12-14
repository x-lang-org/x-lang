// errorcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test weak pointers.

// X 0.0.1 — test/weak.x
module p

import runtime
import weak

// Adapted from example in https://github.com/golang/go/issues/67552#issuecomment-2639661220
function conversion() {
    let mutable p = "hello"
    let a = weak::make(&p)
    let b = a as weak::Pointer<&byte>
    let c = b.value()
    println(**c)
    runtime::keep_alive(p)
}

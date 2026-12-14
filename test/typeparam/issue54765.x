// errorcheck
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that not-in-heap types cannot be used as type
// arguments. (pointer-to-nih types are okay though.)
//x:build cgo

// X 0.0.1 — test/typeparam/issue54765.x
module p

import runtime.cgo

function implicit(mutable ptr: &cgo::Incomplete) {
    g(ptr)
    g(&ptr)
}

function g<T>(_: &T) {
}

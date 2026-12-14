// errorcheck -0 -m -l
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for hash/maphash.

// X 0.0.1 — test/escape_hash_maphash.x
module escape

import hash.maphash

function f() {
    let mutable x = maphash::Hash {}
    x.write_string("foo")
    x.sum64()
}

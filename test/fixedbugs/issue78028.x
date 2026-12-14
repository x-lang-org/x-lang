// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78028.x
module main

let z = { 0: 1 }

function main() {
    _ = ([byte])::with_length_and_capacity(z[0], 1)
}

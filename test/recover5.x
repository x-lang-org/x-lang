// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that recover arguments requirements are enforced by the
// compiler.

// X 0.0.1 — test/recover5.x
module main

function main() {
    _ = recover()
    _ = recover(1)
    _ = recover(1, 2)
}

// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that copy arguments requirements are enforced by the
// compiler.

// X 0.0.1 — test/copy1.x
module main

function main() {
    let si = ([integer])::with_length(8)
    let sf = ([float])::with_length(8)
    _ = copy()
    _ = copy(1, 2, 3)
    _ = si.copy_from("hi")
    _ = si.copy_from(sf)
    _ = 1.copy_from(2)
    _ = 1.copy_from(si)
    _ = si.copy_from(2)
}

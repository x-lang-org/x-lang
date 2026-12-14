// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that append arguments requirements are enforced by the
// compiler.

// X 0.0.1 — test/append1.x
module main

function main() {
    let s = ([integer])::with_length(8)
    _ = append()
    _ = append(s)
    _ = s.appending_all([2, s])
    _ = s.appending(([integer])::with_length(0))
    _ = s.extend(([integer])::with_length(-1))
}

// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import runtime

function main() {
    let mutable a = 1
    runtime::breakpoint()
    _ = ([integer])::with_length(a)
}

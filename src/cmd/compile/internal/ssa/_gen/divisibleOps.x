// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/ssa/_gen/divisibleOps.x
module main

let divisible_ops = ([OpData])::with_length(0)

let divisible_blocks = ([BlockData])::with_length(0)

function init() {
    archs = archs.appending(Arch { name_field: "divisible", ops: divisible_ops, blocks: divisible_blocks, generic: true })
}

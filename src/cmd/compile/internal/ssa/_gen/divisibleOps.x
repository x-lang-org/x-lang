// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/divisibleOps.go
module main

let divisible_ops: [OpData] = []

let divisible_blocks: [BlockData] = []

function init() {
    archs = archs.appending(Arch { name_field: "divisible", ops: divisible_ops, blocks: divisible_blocks, generic: true })
}

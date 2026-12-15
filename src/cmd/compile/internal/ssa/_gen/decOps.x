// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/compile/internal/ssa/_gen/decOps.x
module main

let dec_ops = ([OpData])::with_length(0)

let dec_blocks = ([BlockData])::with_length(0)

function init() {
    archs = archs.appending(Arch { name_field: "dec", ops: dec_ops, blocks: dec_blocks, generic: true })
}

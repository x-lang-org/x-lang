// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/ssa/_gen/divmodOps.x
module main

let divmod_ops = ([OpData])::with_length(0)

let divmod_blocks = ([BlockData])::with_length(0)

function init() {
    archs = archs.appending(Arch { name_field: "divmod", ops: divmod_ops, blocks: divmod_blocks, generic: true })
}

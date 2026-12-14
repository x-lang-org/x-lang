// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/divmodOps.go
module main

let divmod_ops: [OpData] = []

let divmod_blocks: [BlockData] = []

function init() {
    archs = archs.appending(Arch { name_field: "divmod", ops: divmod_ops, blocks: divmod_blocks, generic: true })
}

// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/dec64Ops.go
module main

let dec64_ops: [OpData] = []

let dec64_blocks: [BlockData] = []

function init() {
    archs = archs.appending(Arch { name_field: "dec64", ops: dec64_ops, blocks: dec64_blocks, generic: true })
}

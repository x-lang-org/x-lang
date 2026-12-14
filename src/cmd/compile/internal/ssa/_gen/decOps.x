// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/_gen/decOps.go
module main

let dec_ops: [OpData] = []

let dec_blocks: [BlockData] = []

function init() {
    archs = archs.appending(Arch { name_field: "dec", ops: dec_ops, blocks: dec_blocks, generic: true })
}

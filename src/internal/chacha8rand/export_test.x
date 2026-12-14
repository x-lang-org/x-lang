// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/chacha8rand/export_test.go
module chacha8rand

import unsafe as _

//go:linkname block internal/chacha8rand.Block
export let block = block_inner

//go:linkname block_generic internal/chacha8rand.Block_generic
export let block_generic = block_generic_inner

//go:linkname seed internal/chacha8rand.Seed
export function seed(s: &State) -> [uint64; 4] {
    return s.seed
}

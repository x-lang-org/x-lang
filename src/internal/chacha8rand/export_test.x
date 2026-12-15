// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/chacha8rand/export_test.x
module chacha8rand

import unsafe as _

//x:linkname block internal/chacha8rand.Block
export let block = block_inner

//x:linkname block_generic internal/chacha8rand.Block_generic
export let block_generic = block_generic_inner

//x:linkname seed internal/chacha8rand.Seed
export function seed(s: &State) -> [uint64; 4] {
    return s.seed
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/chacha8rand/export_test.go
module chacha8rand

export let block = block_inner

export let block_generic = block_generic_inner

export function seed(s: &State) -> [uint64; 4] {
    return s.seed
}

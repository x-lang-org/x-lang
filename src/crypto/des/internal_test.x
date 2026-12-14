// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/des/internal_test.go
module des

import testing

export function test_initial_permute(mutable t: &testing::T) {
    {
        let mutable i = 0 as uint
        while i < 64 {
            let bit = (1 as uint64) << i
            let got = permute_initial_block(bit)
            let want = (1 as uint64) << final_permutation[63 - i]
            if got != want {
                t.common.errorf("permute(%x) = %x, want %x", bit, got, want)
            }
            i += 1
        }
    }
}

export function test_final_permute(mutable t: &testing::T) {
    {
        let mutable i = 0 as uint
        while i < 64 {
            let bit = (1 as uint64) << i
            let got = permute_final_block(bit)
            let want = (1 as uint64) << initial_permutation[63 - i]
            if got != want {
                t.common.errorf("permute(%x) = %x, want %x", bit, got, want)
            }
            i += 1
        }
    }
}

// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/dwarf/dwarf_test.go
module dwarf

import reflect
import testing

export function test_seven_bit_enc128(mutable t: &testing::T) {
    t.run("unsigned", function(mutable t: &testing::T) {
        {
            let mutable v = (-255) as int64
            while v < 255 {
                let s = seven_bit_u(v)
                if s == nil {
                    v += 1
                    continue
                }
                let b = append_uleb128(nil, v as uint64)
                if not reflect::deep_equal(b, s) {
                    t.common.errorf("sevenBitU(%d) = %v but AppendUleb128(%d) = %v", v, s, v, b)
                }
                v += 1
            }
        }
    })
    t.run("signed", function(mutable t: &testing::T) {
        {
            let mutable v = (-255) as int64
            while v < 255 {
                let s = seven_bit_s(v)
                if s == nil {
                    v += 1
                    continue
                }
                let b = append_sleb128(nil, v)
                if not reflect::deep_equal(b, s) {
                    t.common.errorf("sevenBitS(%d) = %v but AppendSleb128(%d) = %v", v, s, v, b)
                }
                v += 1
            }
        }
    })
}

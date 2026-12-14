// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/known_bits_test.go
module ssa

import fmt
import iter
import math.bits
import testing
import unsafe as _

//go:linkname all_possible_values_rejection cmd/compile/internal/ssa.allPossibleValuesRejection
// all_possible_values_rejection has identical behavior to allPossibleValues
// but it is implemented with an obviously correct rejection based algorithm.
// We use it to test that allPossibleValues.
function all_possible_values_rejection(value: int64, known: int64, max: int64) -> ((int64) -> boolean) -> unit {
    return function(yield: (int64) -> boolean) {
        {
            let mutable i = 0 as int64
            while i <= max {
                if i & known == value {
                    if not yield(i) {
                        return
                    }
                }
                let (next, overflow) = bits::add64(i as uint64, 1, 0)
                if overflow != 0 {
                    break
                }
                i = next as int64
            }
        }
    }
}

//go:linkname test_all_possible_values cmd/compile/internal/ssa.TestAllPossibleValues
export function test_all_possible_values(mutable t: &testing::T) {
    // We can't test too much since it scales exponentially with the number of unknown bits.
    const TRY_MASK = 0b0111_1111 as int64
    {
        let mutable i = 0 as int64
        while i as uint64 <= TRY_MASK as uint64 {
            let unknown = ~i
            let known = i | ~TRY_MASK
            for value in all_possible_values_rejection(0, unknown, TRY_MASK) {
                t.run(fmt::sprintf("%v", KnownBitsEntry { known: known, value: value }), function(mutable t: &testing::T) {
                    let (truth, truth_stop) = iter::pull(all_possible_values_rejection(value, known, TRY_MASK))
                    defer truth_stop()
                    let (dut, dut_stop) = iter::pull(all_possible_values(value, known))
                    defer dut_stop()
                    {
                        let mutable i = 0 as int64
                        loop {
                            let (want, want_ok) = truth()
                            let (got, got_ok) = dut()
                            if want_ok != got_ok {
                                t.fatalf("unexpected ok at iteration %d: got %v, want %v", i, got_ok, want_ok)
                            }
                            if not got_ok {
                                break
                            }
                            if got != want {
                                t.errorf("unexpected value at iteration %d: got %b, want %b", i, got as uint64, want as uint64)
                            }
                            i += 1
                        }
                    }
                })
            }
            i += 1
        }
    }
}

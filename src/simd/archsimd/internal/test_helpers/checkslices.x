// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/archsimd/internal/test_helpers/checkslices.go
module test_helpers

import math
import testing

interface Signed = integer | int8 | int16 | int32 | int64

interface IntegerValue = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr

interface FloatValue = float32 | float

interface Number = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float

export function check_slices<T: Number>(mutable t: &testing::T, got: [T], want: [T]) -> boolean {
    t.common.helper()
    return check_slices_log_input<T>(t, got, want, 0.0, nil)
}

// check_slices_log_input compares two slices for equality,
// reporting a test error if there is a problem,
// and also consumes the two slices so that a
// test/benchmark won't be dead-code eliminated.
export function check_slices_log_input<T: Number>(mutable t: &testing::T, got: [T], want: [T], flakiness: float, log_input: () -> unit) -> boolean {
    t.common.helper()
    let z: T = T::zero()
    for i in 0..<want.length() {
        if got[i] != want[i] {
            let ia: any = got[i]
            let ib: any = want[i]
            when ia is {
                float32 as x => {
                    let y = assert_as<float32>(ib)
                    if math::is_nan(x as float) and math::is_nan(y as float) {
                        continue
                    }
                    if flakiness > 0 {
                        if y == 0 {
                            if math::abs(x as float) < flakiness {
                                continue
                            }
                        } else {
                            if math::abs(((x - y) / y) as float) < flakiness {
                                continue
                            }
                        }
                    }
                }
                float as x => {
                    let y = assert_as<float>(ib)
                    if math::is_nan(x) and math::is_nan(y) {
                        continue
                    }
                    if flakiness > 0 {
                        if y == 0 {
                            if math::abs(x) < flakiness {
                                continue
                            }
                        } else if math::abs((x - y) / y) < flakiness {
                            continue
                        }
                    }
                }
                _ => {
                }
            }
            t.common.logf("For %T vector elements:", z)
            t.common.logf("got =%v", got)
            t.common.logf("want=%v", want)
            if log_input != nil {
                log_input()
            }
            t.common.errorf("at index %d, got=%v, want=%v", i, got[i], want[i])
            return false
        } else if got[i] == 0 {
            let ia: any = got[i]
            let ib: any = want[i]
            when ia is {
                float32 as x => {
                    let y = assert_as<float32>(ib)
                    if math::float32bits(x) != math::float32bits(y) {
                        t.common.logf("For %T vector elements:", z)
                        t.common.logf("got =%v", got)
                        t.common.logf("want=%v", want)
                        if log_input != nil {
                            log_input()
                        }
                        t.common.errorf("at index %d, different signs of zero", i)
                        return false
                    }
                }
                float as x => {
                    let y = assert_as<float>(ib)
                    if math::float64bits(x) != math::float64bits(y) {
                        t.common.logf("For %T vector elements:", z)
                        t.common.logf("got =%v", got)
                        t.common.logf("want=%v", want)
                        if log_input != nil {
                            log_input()
                        }
                        t.common.errorf("at index %d, different signs of zero", i)
                        return false
                    }
                }
                _ => {
                }
            }
        }
    }
    return true
}

// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/ssa/prove_test.go
module ssa

import math
import math.bits
import testing
import unsafe as _

//go:linkname test_limit_unary_op_signed8 cmd/compile/internal/ssa.testLimitUnaryOpSigned8
function test_limit_unary_op_signed8(mutable t: &testing::T, op_name: string, init_limit: Limit, op: (Limit, uint) -> Limit, op_impl: (int8) -> int8) {
    {
        let mutable min = math::MIN_INT8
        while min <= math::MAX_INT8 {
            {
                let mutable max = min
                while max <= math::MAX_INT8 {
                    let mutable real_smallest = math::MAX_INT8 as int8
                    let mutable real_biggest = math::MIN_INT8 as int8
                    {
                        let mutable i = min
                        while i <= max {
                            let result = op_impl(i as int8)
                            if result < real_smallest {
                                real_smallest = result
                            }
                            if result > real_biggest {
                                real_biggest = result
                            }
                            i += 1
                        }
                    }
                    let mutable l = Limit { min: min as int64, max: max as int64, umin: 0, umax: math::MAX_UINT64 }
                    l = op(l, 8)
                    l = l.intersect(init_limit)
                    if l.min != real_smallest as int64 or l.max != real_biggest as int64 {
                        t.errorf("%s(%d..%d) = %d..%d; want %d..%d", op_name, min, max, l.min, l.max, real_smallest, real_biggest)
                    }
                    max += 1
                }
            }
            min += 1
        }
    }
}

//go:linkname test_limit_unary_op_unsigned8 cmd/compile/internal/ssa.testLimitUnaryOpUnsigned8
function test_limit_unary_op_unsigned8(mutable t: &testing::T, op_name: string, init_limit: Limit, op: (Limit, uint) -> Limit, op_impl: (uint8) -> uint8) {
    {
        let mutable min = 0
        while min <= math::MAX_UINT8 {
            {
                let mutable max = min
                while max <= math::MAX_UINT8 {
                    let mutable real_smallest = math::MAX_UINT8 as uint8
                    let mutable real_biggest = 0 as uint8
                    {
                        let mutable i = min
                        while i <= max {
                            let result = op_impl(i as uint8)
                            if result < real_smallest {
                                real_smallest = result
                            }
                            if result > real_biggest {
                                real_biggest = result
                            }
                            i += 1
                        }
                    }
                    let mutable l = Limit { min: math::MIN_INT64, max: math::MAX_INT64, umin: min as uint64, umax: max as uint64 }
                    l = op(l, 8)
                    l = l.intersect(init_limit)
                    if l.umin != real_smallest as uint64 or l.umax != real_biggest as uint64 {
                        t.errorf("%s(%d..%d) = %d..%d; want %d..%d", op_name, min, max, l.umin, l.umax, real_smallest, real_biggest)
                    }
                    max += 1
                }
            }
            min += 1
        }
    }
}

//go:linkname test_limit_neg_signed cmd/compile/internal/ssa.TestLimitNegSigned
export function test_limit_neg_signed(t: &testing::T) {
    test_limit_unary_op_signed8(t, "neg", no_limit_for_bitsize(8), Limit::neg, function(x: int8) -> int8 {
        return -x
    })
}

//go:linkname test_limit_neg_unsigned cmd/compile/internal/ssa.TestLimitNegUnsigned
export function test_limit_neg_unsigned(t: &testing::T) {
    test_limit_unary_op_unsigned8(t, "neg", no_limit_for_bitsize(8), Limit::neg, function(x: uint8) -> uint8 {
        return -x
    })
}

//go:linkname test_limit_com_signed cmd/compile/internal/ssa.TestLimitComSigned
export function test_limit_com_signed(t: &testing::T) {
    test_limit_unary_op_signed8(t, "com", no_limit_for_bitsize(8), Limit::com, function(x: int8) -> int8 {
        return ~x
    })
}

//go:linkname test_limit_com_unsigned cmd/compile/internal/ssa.TestLimitComUnsigned
export function test_limit_com_unsigned(t: &testing::T) {
    test_limit_unary_op_unsigned8(t, "com", no_limit_for_bitsize(8), Limit::com, function(x: uint8) -> uint8 {
        return ~x
    })
}

//go:linkname test_limit_ctz_unsigned cmd/compile/internal/ssa.TestLimitCtzUnsigned
export function test_limit_ctz_unsigned(t: &testing::T) {
    test_limit_unary_op_unsigned8(t, "ctz", Limit { min: -128, max: 127, umin: 0, umax: 8 }, Limit::ctz, function(x: uint8) -> uint8 {
        return bits::trailing_zeros8(x) as uint8
    })
}

//go:linkname test_limit_bitlen_unsigned cmd/compile/internal/ssa.TestLimitBitlenUnsigned
export function test_limit_bitlen_unsigned(t: &testing::T) {
    test_limit_unary_op_unsigned8(t, "bitlen", Limit { min: -128, max: 127, umin: 0, umax: 8 }, Limit::bitlen, function(x: uint8) -> uint8 {
        return bits::len8(x) as uint8
    })
}

//go:linkname test_limit_popcount_unsigned cmd/compile/internal/ssa.TestLimitPopcountUnsigned
export function test_limit_popcount_unsigned(t: &testing::T) {
    test_limit_unary_op_unsigned8(t, "popcount", Limit { min: -128, max: 127, umin: 0, umax: 8 }, Limit::popcount, function(x: uint8) -> uint8 {
        return bits::ones_count8(x) as uint8
    })
}

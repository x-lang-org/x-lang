// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/const_test.go
module math_test

import testing
import math as .
import unsafe as _

//go:linkname test_max_uint math.TestMaxUint
export function test_max_uint(mutable t: &testing::T) {
    {
        let v = MAX_UINT as uint
        if v + 1 != 0 {
            t.errorf("MaxUint should wrap around to zero: %d", v + 1)
        }
    }
    {
        let v = MAX_UINT8 as uint8
        if v + 1 != 0 {
            t.errorf("MaxUint8 should wrap around to zero: %d", v + 1)
        }
    }
    {
        let v = MAX_UINT16 as uint16
        if v + 1 != 0 {
            t.errorf("MaxUint16 should wrap around to zero: %d", v + 1)
        }
    }
    {
        let v = MAX_UINT32 as uint32
        if v + 1 != 0 {
            t.errorf("MaxUint32 should wrap around to zero: %d", v + 1)
        }
    }
    {
        let v = MAX_UINT64 as uint64
        if v + 1 != 0 {
            t.errorf("MaxUint64 should wrap around to zero: %d", v + 1)
        }
    }
}

//go:linkname test_max_int math.TestMaxInt
export function test_max_int(mutable t: &testing::T) {
    {
        let v = MAX_INT as integer
        if v + 1 != MIN_INT {
            t.errorf("MaxInt should wrap around to MinInt: %d", v + 1)
        }
    }
    {
        let v = MAX_INT8 as int8
        if v + 1 != MIN_INT8 {
            t.errorf("MaxInt8 should wrap around to MinInt8: %d", v + 1)
        }
    }
    {
        let v = MAX_INT16 as int16
        if v + 1 != MIN_INT16 {
            t.errorf("MaxInt16 should wrap around to MinInt16: %d", v + 1)
        }
    }
    {
        let v = MAX_INT32 as int32
        if v + 1 != MIN_INT32 {
            t.errorf("MaxInt32 should wrap around to MinInt32: %d", v + 1)
        }
    }
    {
        let v = MAX_INT64 as int64
        if v + 1 != MIN_INT64 {
            t.errorf("MaxInt64 should wrap around to MinInt64: %d", v + 1)
        }
    }
}

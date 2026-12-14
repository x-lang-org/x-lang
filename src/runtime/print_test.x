// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/print_test.go
module runtime_test

import math
import runtime
import testing
import unsafe as _

//go:linkname fuzz_print_float64 runtime.FuzzPrintFloat64
export function fuzz_print_float64(mutable f: &testing::F) {
    f.add(math::SMALLEST_NONZERO_FLOAT64)
    f.add(math::MAX_FLOAT64)
    f.add(-1.7976931348623157e+308)
    f.fuzz(function(mutable t: &testing::T, v: float) {
        let s = runtime::dump_print(v)
        if s.length() > runtime::float64_bytes {
            t.errorf("print(%f) got %s (len %d) want len <= %d", v, s, s.length(), runtime::float64_bytes)
        }
    })
}

//go:linkname fuzz_print_float32 runtime.FuzzPrintFloat32
export function fuzz_print_float32(mutable f: &testing::F) {
    f.add(math::SMALLEST_NONZERO_FLOAT32 as float32)
    f.add(math::MAX_FLOAT32 as float32)
    f.add((-1.06338233e+37) as float32)
    f.fuzz(function(mutable t: &testing::T, v: float32) {
        let s = runtime::dump_print(v)
        if s.length() > runtime::float32_bytes {
            t.errorf("print(%f) got %s (len %d) want len <= %d", v, s, s.length(), runtime::float32_bytes)
        }
    })
}

//go:linkname fuzz_print_complex128 runtime.FuzzPrintComplex128
export function fuzz_print_complex128(mutable f: &testing::F) {
    f.add(math::SMALLEST_NONZERO_FLOAT64, math::SMALLEST_NONZERO_FLOAT64)
    f.add(math::MAX_FLOAT64, math::MAX_FLOAT64)
    f.add(-1.7976931348623157e+308, -1.7976931348623157e+308)
    f.fuzz(function(mutable t: &testing::T, r: float, i: float) {
        let v = complex(r, i)
        let s = runtime::dump_print(v)
        if s.length() > runtime::complex128_bytes {
            t.errorf("print(%f) got %s (len %d) want len <= %d", v, s, s.length(), runtime::complex128_bytes)
        }
    })
}

//go:linkname fuzz_print_complex64 runtime.FuzzPrintComplex64
export function fuzz_print_complex64(mutable f: &testing::F) {
    f.add(math::SMALLEST_NONZERO_FLOAT32 as float32, math::SMALLEST_NONZERO_FLOAT32 as float32)
    f.add(math::MAX_FLOAT32 as float32, math::MAX_FLOAT32 as float32)
    f.add((-1.06338233e+37) as float32, (-1.06338233e+37) as float32)
    f.fuzz(function(mutable t: &testing::T, r: float32, i: float32) {
        let v = complex(r, i)
        let s = runtime::dump_print(v)
        if s.length() > runtime::complex64_bytes {
            t.errorf("print(%f) got %s (len %d) want len <= %d", v, s, s.length(), runtime::complex64_bytes)
        }
    })
}

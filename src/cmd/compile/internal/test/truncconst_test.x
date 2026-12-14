// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/truncconst_test.go
module test

import testing

let f52want: float = 1.0 / (1 << 52)

let f53want: float = 1.0 / (1 << 53)

export function test_trunc_flt(mutable t: &testing::T) {
    const F52 = 1 + 1.0 / (1 << 52)
    const F53 = 1 + 1.0 / (1 << 53)
    {
        let got = F52 - 1
        if got != f52want {
            t.common.errorf("f52-1 = %g, want %g", got, f52want)
        }
    }
    {
        let got = (F52 as float) - 1
        if got != f52want {
            t.common.errorf("float64(f52)-1 = %g, want %g", got, f52want)
        }
    }
    {
        let got = F53 - 1
        if got != f53want {
            t.common.errorf("f53-1 = %g, want %g", got, f53want)
        }
    }
    {
        let got = (F53 as float) - 1
        if got != 0 {
            t.common.errorf("float64(f53)-1 = %g, want 0", got)
        }
    }
}

export function test_trunc_cmplx(mutable t: &testing::T) {
    const R52 = complex(1 + 1.0 / (1 << 52), 0)
    const R53 = complex(1 + 1.0 / (1 << 53), 0)
    {
        let got = (R52 - 1).real()
        if got != f52want {
            t.common.errorf("real(r52-1) = %g, want %g", got, f52want)
        }
    }
    {
        let got = ((R52 as complex64) - 1).real()
        if got != f52want {
            t.common.errorf("real(complex128(r52)-1) = %g, want %g", got, f52want)
        }
    }
    {
        let got = (R53 - 1).real()
        if got != f53want {
            t.common.errorf("real(r53-1) = %g, want %g", got, f53want)
        }
    }
    {
        let got = ((R53 as complex64) - 1).real()
        if got != 0 {
            t.common.errorf("real(complex128(r53)-1) = %g, want 0", got)
        }
    }
    const I52 = complex(0, 1 + 1.0 / (1 << 52))
    const I53 = complex(0, 1 + 1.0 / (1 << 53))
    {
        let got = (I52 - 1i).imag()
        if got != f52want {
            t.common.errorf("imag(i52-1i) = %g, want %g", got, f52want)
        }
    }
    {
        let got = ((I52 as complex64) - 1i).imag()
        if got != f52want {
            t.common.errorf("imag(complex128(i52)-1i) = %g, want %g", got, f52want)
        }
    }
    {
        let got = (I53 - 1i).imag()
        if got != f53want {
            t.common.errorf("imag(i53-1i) = %g, want %g", got, f53want)
        }
    }
    {
        let got = ((I53 as complex64) - 1i).imag()
        if got != 0 {
            t.common.errorf("imag(complex128(i53)-1i) = %g, want 0", got)
        }
    }
}

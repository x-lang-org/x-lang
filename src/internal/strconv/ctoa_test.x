// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/ctoa_test.go
module strconv_test

import internal.strconv as .
import testing

export function test_format_complex(mutable t: &testing::T) {
    let tests: [struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string }] = [struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 1 + 2i,
        fmt: 'g',
        prec: -1,
        bit_size: 128,
        out: "(1+2i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 3 - 4i,
        fmt: 'g',
        prec: -1,
        bit_size: 128,
        out: "(3-4i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: -5 + 6i,
        fmt: 'g',
        prec: -1,
        bit_size: 128,
        out: "(-5+6i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: -7 - 8i,
        fmt: 'g',
        prec: -1,
        bit_size: 128,
        out: "(-7-8i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 3.14159 + 0.00123i,
        fmt: 'e',
        prec: 3,
        bit_size: 128,
        out: "(3.142e+00+1.230e-03i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 3.14159 + 0.00123i,
        fmt: 'f',
        prec: 3,
        bit_size: 128,
        out: "(3.142+0.001i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 3.14159 + 0.00123i,
        fmt: 'g',
        prec: 3,
        bit_size: 128,
        out: "(3.14+0.00123i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 1.2345678901234567 + 9.876543210987654i,
        fmt: 'f',
        prec: -1,
        bit_size: 128,
        out: "(1.2345678901234567+9.876543210987654i)",
    }, struct { c: complex64, fmt: byte, prec: integer, bit_size: integer, out: string } {
        c: 1.2345678901234567 + 9.876543210987654i,
        fmt: 'f',
        prec: -1,
        bit_size: 64,
        out: "(1.2345679+9.876543i)",
    }]
    for test in tests {
        let out = format_complex(test.c, test.fmt, test.prec, test.bit_size)
        if out != test.out {
            t.common.fatalf("FormatComplex(%v, %q, %d, %d) = %q; want %q", test.c, test.fmt, test.prec, test.bit_size, out, test.out)
        }
    }
}

export function test_format_complex_invalid_bit_size(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.common.fatalf("expected panic due to invalid bitSize")
            }
        }
    }()
    _ = format_complex(1 + 2i, 'g', -1, 100)
}

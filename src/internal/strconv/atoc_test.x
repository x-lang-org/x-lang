// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/atoc_test.go
module strconv_test

import internal.strconv as .
import math
import math.cmplx
import testing

let infp0 = complex(math::inf(+1), 0)

let infm0 = complex(math::inf(-1), 0)

let inf0p = complex(0, math::inf(+1))

let inf0m = complex(0, math::inf(-1))

let infpp = complex(math::inf(+1), math::inf(+1))

let infpm = complex(math::inf(+1), math::inf(-1))

let infmp = complex(math::inf(-1), math::inf(+1))

let infmm = complex(math::inf(-1), math::inf(-1))

struct AtocTest {
    in: string,
    out: complex64,
    err: Error,
}

export function test_parse_complex(mutable t: &testing::T) {
    let mutable tests: [AtocTest] = [
        AtocTest { in: "", out: 0, err: ERR_SYNTAX },
        AtocTest { in: " ", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "(", out: 0, err: ERR_SYNTAX },
        AtocTest { in: ")", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "i", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "+i", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "-i", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "1I", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "10  + 5i", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "3+", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "3+5", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "3+5+5i", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "()", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "(i)", out: 0, err: ERR_SYNTAX }, AtocTest { in: "(0)", out: 0, err: nil },
        AtocTest { in: "(1i)", out: 1i, err: nil },
        AtocTest { in: "(3.0+5.5i)", out: 3.0 + 5.5i, err: nil },
        AtocTest { in: "(1)+1i", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "(3.0+5.5i", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "3.0+5.5i)", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "NaN", out: complex(math::nan(), 0), err: nil },
        AtocTest { in: "NANi", out: complex(0, math::nan()), err: nil },
        AtocTest { in: "nan+nAni", out: complex(math::nan(), math::nan()), err: nil },
        AtocTest { in: "+NaN", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "-NaN", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "NaN-NaNi", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "Inf", out: infp0, err: nil },
        AtocTest { in: "+inf", out: infp0, err: nil },
        AtocTest { in: "-inf", out: infm0, err: nil },
        AtocTest { in: "Infinity", out: infp0, err: nil },
        AtocTest { in: "+INFINITY", out: infp0, err: nil },
        AtocTest { in: "-infinity", out: infm0, err: nil },
        AtocTest { in: "+infi", out: inf0p, err: nil },
        AtocTest { in: "0-infinityi", out: inf0m, err: nil },
        AtocTest { in: "Inf+Infi", out: infpp, err: nil },
        AtocTest { in: "+Inf-Infi", out: infpm, err: nil },
        AtocTest { in: "-Infinity+Infi", out: infmp, err: nil },
        AtocTest { in: "inf-inf", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "0", out: 0, err: nil }, AtocTest { in: "0i", out: 0, err: nil },
        AtocTest { in: "-0.0i", out: 0, err: nil }, AtocTest { in: "0+0.0i", out: 0, err: nil },
        AtocTest { in: "0e+0i", out: 0, err: nil }, AtocTest { in: "0e-0+0i", out: 0, err: nil },
        AtocTest { in: "-0.0-0.0i", out: 0, err: nil },
        AtocTest { in: "0e+012345", out: 0, err: nil },
        AtocTest { in: "0x0p+012345i", out: 0, err: nil },
        AtocTest { in: "0x0.00p-012345i", out: 0, err: nil },
        AtocTest { in: "+0e-0+0e-0i", out: 0, err: nil },
        AtocTest { in: "0e+0+0e+0i", out: 0, err: nil },
        AtocTest { in: "-0e+0-0e+0i", out: 0, err: nil },
        AtocTest { in: "0.1", out: 0.1, err: nil },
        AtocTest { in: "0.1i", out: 0 + 0.1i, err: nil },
        AtocTest { in: "0.123", out: 0.123, err: nil },
        AtocTest { in: "0.123i", out: 0 + 0.123i, err: nil },
        AtocTest { in: "0.123+0.123i", out: 0.123 + 0.123i, err: nil },
        AtocTest { in: "99", out: 99, err: nil }, AtocTest { in: "+99", out: 99, err: nil },
        AtocTest { in: "-99", out: -99, err: nil }, AtocTest { in: "+1i", out: 1i, err: nil },
        AtocTest { in: "-1i", out: -1i, err: nil },
        AtocTest { in: "+3+1i", out: 3 + 1i, err: nil },
        AtocTest { in: "30+3i", out: 30 + 3i, err: nil },
        AtocTest { in: "+3e+3-3e+3i", out: 3e+3 - 3e+3i, err: nil },
        AtocTest { in: "+3e+3+3e+3i", out: 3e+3 + 3e+3i, err: nil },
        AtocTest { in: "+3e+3+3e+3i+", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "0.1", out: 0.1, err: nil },
        AtocTest { in: "0.1i", out: 0 + 0.1i, err: nil },
        AtocTest { in: "0.1_2_3", out: 0.123, err: nil },
        AtocTest { in: "+0x_3p3i", out: 0x3p3i, err: nil },
        AtocTest { in: "0_0+0x_0p0i", out: 0, err: nil },
        AtocTest { in: "0x_10.3p-8+0x3p3i", out: 0x10.3p-8 + 0x3p3i, err: nil },
        AtocTest { in: "+0x_1_0.3p-8+0x_3_0p3i", out: 0x10.3p-8 + 0x30p3i, err: nil },
        AtocTest { in: "0x1_0.3p+8-0x_3p3i", out: 0x10.3p+8 - 0x3p3i, err: nil },
        AtocTest { in: "0x10.3p-8+0x3p3i", out: 0x10.3p-8 + 0x3p3i, err: nil },
        AtocTest { in: "+0x10.3p-8+0x3p3i", out: 0x10.3p-8 + 0x3p3i, err: nil },
        AtocTest { in: "0x10.3p+8-0x3p3i", out: 0x10.3p+8 - 0x3p3i, err: nil },
        AtocTest { in: "0x1p0", out: 1, err: nil }, AtocTest { in: "0x1p1", out: 2, err: nil },
        AtocTest { in: "0x1p-1", out: 0.5, err: nil },
        AtocTest { in: "0x1ep-1", out: 15, err: nil },
        AtocTest { in: "-0x1ep-1", out: -15, err: nil },
        AtocTest { in: "-0x2p3", out: -16, err: nil },
        AtocTest { in: "0x1e2", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "1p2", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "0x1e2i", out: 0, err: ERR_SYNTAX },
        AtocTest { in: "+0x1p1024", out: infp0, err: ERR_RANGE },
        AtocTest { in: "-0x1p1024", out: infm0, err: ERR_RANGE },
        AtocTest { in: "+0x1p1024i", out: inf0p, err: ERR_RANGE },
        AtocTest { in: "-0x1p1024i", out: inf0m, err: ERR_RANGE },
        AtocTest { in: "+0x1p1024+0x1p1024i", out: infpp, err: ERR_RANGE },
        AtocTest { in: "+0x1p1024-0x1p1024i", out: infpm, err: ERR_RANGE },
        AtocTest { in: "-0x1p1024+0x1p1024i", out: infmp, err: ERR_RANGE },
        AtocTest { in: "-0x1p1024-0x1p1024i", out: infmm, err: ERR_RANGE },
        AtocTest { in: "+0x1.fffffffffffff7fffp1023+0x1.fffffffffffff7fffp1023i", out: 1.7976931348623157e+308 + 1.7976931348623157e+308i, err: nil },
        AtocTest { in: "+0x1.fffffffffffff7fffp1023-0x1.fffffffffffff7fffp1023i", out: 1.7976931348623157e+308 - 1.7976931348623157e+308i, err: nil },
        AtocTest { in: "-0x1.fffffffffffff7fffp1023+0x1.fffffffffffff7fffp1023i", out: -1.7976931348623157e+308 + 1.7976931348623157e+308i, err: nil },
        AtocTest { in: "-0x1.fffffffffffff7fffp1023-0x1.fffffffffffff7fffp1023i", out: -1.7976931348623157e+308 - 1.7976931348623157e+308i, err: nil },
        AtocTest { in: "+0x1.fffffffffffff8p1023", out: infp0, err: ERR_RANGE },
        AtocTest { in: "-0x1fffffffffffff.8p+971", out: infm0, err: ERR_RANGE },
        AtocTest { in: "+0x1.fffffffffffff8p1023i", out: inf0p, err: ERR_RANGE },
        AtocTest { in: "-0x1fffffffffffff.8p+971i", out: inf0m, err: ERR_RANGE },
        AtocTest { in: "+0x1.fffffffffffff8p1023+0x1.fffffffffffff8p1023i", out: infpp, err: ERR_RANGE },
        AtocTest { in: "+0x1.fffffffffffff8p1023-0x1.fffffffffffff8p1023i", out: infpm, err: ERR_RANGE },
        AtocTest { in: "-0x1fffffffffffff.8p+971+0x1fffffffffffff.8p+971i", out: infmp, err: ERR_RANGE },
        AtocTest { in: "-0x1fffffffffffff8p+967-0x1fffffffffffff8p+967i", out: infmm, err: ERR_RANGE },
        AtocTest { in: "1e308+1e308i", out: 1e+308 + 1e+308i, err: nil },
        AtocTest { in: "2e308+2e308i", out: infpp, err: ERR_RANGE },
        AtocTest { in: "1e309+1e309i", out: infpp, err: ERR_RANGE },
        AtocTest { in: "0x1p1025+0x1p1025i", out: infpp, err: ERR_RANGE },
        AtocTest { in: "2e308", out: infp0, err: ERR_RANGE },
        AtocTest { in: "1e309", out: infp0, err: ERR_RANGE },
        AtocTest { in: "0x1p1025", out: infp0, err: ERR_RANGE },
        AtocTest { in: "2e308i", out: inf0p, err: ERR_RANGE },
        AtocTest { in: "1e309i", out: inf0p, err: ERR_RANGE },
        AtocTest { in: "0x1p1025i", out: inf0p, err: ERR_RANGE },
        AtocTest { in: "+1e310+1e310i", out: infpp, err: ERR_RANGE },
        AtocTest { in: "+1e310-1e310i", out: infpm, err: ERR_RANGE },
        AtocTest { in: "-1e310+1e310i", out: infmp, err: ERR_RANGE },
        AtocTest { in: "-1e310-1e310i", out: infmm, err: ERR_RANGE },
        AtocTest { in: "1e-4294967296", out: 0, err: nil },
        AtocTest { in: "1e-4294967296i", out: 0, err: nil },
        AtocTest { in: "1e-4294967296+1i", out: 1i, err: nil },
        AtocTest { in: "1+1e-4294967296i", out: 1, err: nil },
        AtocTest { in: "1e-4294967296+1e-4294967296i", out: 0, err: nil },
        AtocTest { in: "1e+4294967296", out: infp0, err: ERR_RANGE },
        AtocTest { in: "1e+4294967296i", out: inf0p, err: ERR_RANGE },
        AtocTest { in: "1e+4294967296+1e+4294967296i", out: infpp, err: ERR_RANGE },
        AtocTest { in: "1e+4294967296-1e+4294967296i", out: infpm, err: ERR_RANGE }
    ]
    for i in 0..<tests.length() {
        let test = &tests[i]
        let (c, e) = parse_complex(test.in, 128)
        if not same_complex(c, test.out) or e != test.err {
            t.common.errorf("ParseComplex(%s, 128) = %v, %v, want %v, %v", test.in, c, e, test.out, test.err)
        }
        if test.out as complex32 as complex64 == test.out {
            let (c, e) = parse_complex(test.in, 64)
            let c64 = c as complex32
            if not same_complex(c64 as complex64, test.out) or e != test.err {
                t.common.errorf("ParseComplex(%s, 64) = %v, %v, want %v, %v", test.in, c, e, test.out, test.err)
            }
        }
    }
}

function same_complex(c1: complex64, c2: complex64) -> boolean {
    return (cmplx::is_nan(c1) and cmplx::is_nan(c2)) or c1 == c2
}

// Issue 42297: allow ParseComplex(s, not_32_or_64) for legacy reasons
export function test_parse_complex_incorrect_bit_size(mutable t: &testing::T) {
    const S = "1.5e308+1.0e307i"
    const WANT = 1.5e308 + 1.0e307i
    for bit_size in [0, 10, 100, 256] {
        let (c, err) = parse_complex(S, bit_size)
        if err != nil {
            t.common.fatalf("ParseComplex(%q, %d) gave error %s", S, bit_size, err)
        }
        if c != WANT {
            t.common.fatalf("ParseComplex(%q, %d) = %g (expected %g)", S, bit_size, c, WANT)
        }
    }
}

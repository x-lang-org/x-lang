// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/big/decimal_test.x
module big

import fmt
import testing
import unsafe as _

//x:linkname test_decimal_string math/big.TestDecimalString
export function test_decimal_string(mutable t: &testing::T) {
    for test in (([struct { x: Decimal, want: string }]) { struct { x: Decimal, want: string } { want: "0" }, struct { x: Decimal, want: string } { x: Decimal { mant: nil, exp: 1000 }, want: "0" }, struct { x: Decimal, want: string } { x: Decimal { mant: "12345" as [byte], exp: 0 }, want: "0.12345" }, struct { x: Decimal, want: string } { x: Decimal { mant: "12345" as [byte], exp: -3 }, want: "0.00012345" }, struct { x: Decimal, want: string } { x: Decimal { mant: "12345" as [byte], exp: +3 }, want: "123.45" }, struct { x: Decimal, want: string } { x: Decimal { mant: "12345" as [byte], exp: +10 }, want: "1234500000" } }) {
        {
            let got = test.x.string()
            if got != test.want {
                t.errorf("%v == %s; want %s", test.x, got, test.want)
            }
        }
    }
}

//x:linkname test_decimal_init math/big.TestDecimalInit
export function test_decimal_init(mutable t: &testing::T) {
    for test in (([struct { x: Word, shift: integer, want: string }]) { struct { x: Word, shift: integer, want: string } { x: 0, shift: 0, want: "0" }, struct { x: Word, shift: integer, want: string } { x: 0, shift: -100, want: "0" }, struct { x: Word, shift: integer, want: string } { x: 0, shift: 100, want: "0" }, struct { x: Word, shift: integer, want: string } { x: 1, shift: 0, want: "1" }, struct { x: Word, shift: integer, want: string } { x: 1, shift: 10, want: "1024" }, struct { x: Word, shift: integer, want: string } { x: 1, shift: 100, want: "1267650600228229401496703205376" }, struct { x: Word, shift: integer, want: string } { x: 1, shift: -100, want: "0.0000000000000000000000000000007888609052210118054117285652827862296732064351090230047702789306640625" }, struct { x: Word, shift: integer, want: string } { x: 12345678, shift: 8, want: "3160493568" }, struct { x: Word, shift: integer, want: string } { x: 12345678, shift: -8, want: "48225.3046875" }, struct { x: Word, shift: integer, want: string } { x: 195312, shift: 9, want: "99999744" }, struct { x: Word, shift: integer, want: string } { x: 1953125, shift: 9, want: "1000000000" } }) {
        let mutable d = Decimal {}
        d.init(Nat { test.x }.norm(), test.shift)
        {
            let got = d.string()
            if got != test.want {
                t.errorf("%d << %d == %s; want %s", test.x, test.shift, got, test.want)
            }
        }
    }
}

//x:linkname test_decimal_rounding math/big.TestDecimalRounding
export function test_decimal_rounding(mutable t: &testing::T) {
    for test in (([struct { x: uint64, n: integer, down: string, even: string, up: string }]) { struct { x: uint64, n: integer, down: string, even: string, up: string } { x: 0, n: 0, down: "0", even: "0", up: "0" }, struct { x: uint64, n: integer, down: string, even: string, up: string } { x: 0, n: 1, down: "0", even: "0", up: "0" }, struct { x: uint64, n: integer, down: string, even: string, up: string } { x: 1, n: 0, down: "0", even: "0", up: "10" }, struct { x: uint64, n: integer, down: string, even: string, up: string } { x: 5, n: 0, down: "0", even: "0", up: "10" }, struct { x: uint64, n: integer, down: string, even: string, up: string } { x: 9, n: 0, down: "0", even: "10", up: "10" }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 15,
        n: 1,
        down: "10",
        even: "20",
        up: "20",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 45,
        n: 1,
        down: "40",
        even: "40",
        up: "50",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 95,
        n: 1,
        down: "90",
        even: "100",
        up: "100",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 12344999,
        n: 4,
        down: "12340000",
        even: "12340000",
        up: "12350000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 12345000,
        n: 4,
        down: "12340000",
        even: "12340000",
        up: "12350000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 12345001,
        n: 4,
        down: "12340000",
        even: "12350000",
        up: "12350000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 23454999,
        n: 4,
        down: "23450000",
        even: "23450000",
        up: "23460000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 23455000,
        n: 4,
        down: "23450000",
        even: "23460000",
        up: "23460000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 23455001,
        n: 4,
        down: "23450000",
        even: "23460000",
        up: "23460000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 99994999,
        n: 4,
        down: "99990000",
        even: "99990000",
        up: "100000000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 99995000,
        n: 4,
        down: "99990000",
        even: "100000000",
        up: "100000000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 99999999,
        n: 4,
        down: "99990000",
        even: "100000000",
        up: "100000000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 12994999,
        n: 4,
        down: "12990000",
        even: "12990000",
        up: "13000000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 12995000,
        n: 4,
        down: "12990000",
        even: "13000000",
        up: "13000000",
    }, struct { x: uint64, n: integer, down: string, even: string, up: string } {
        x: 12999999,
        n: 4,
        down: "12990000",
        even: "13000000",
        up: "13000000",
    } }) {
        let x = (nil as Nat).set_uint64(test.x)
        let mutable d = Decimal {}
        d.init(x, 0)
        d.round_down(test.n)
        {
            let got = d.string()
            if got != test.down {
                t.errorf("roundDown(%d, %d) = %s; want %s", test.x, test.n, got, test.down)
            }
        }
        d.init(x, 0)
        d.round(test.n)
        {
            let got = d.string()
            if got != test.even {
                t.errorf("round(%d, %d) = %s; want %s", test.x, test.n, got, test.even)
            }
        }
        d.init(x, 0)
        d.round_up(test.n)
        {
            let got = d.string()
            if got != test.up {
                t.errorf("roundUp(%d, %d) = %s; want %s", test.x, test.n, got, test.up)
            }
        }
    }
}

let mutable sink: string

//x:linkname benchmark_decimal_conversion math/big.BenchmarkDecimalConversion
export function benchmark_decimal_conversion(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            {
                let mutable shift = -100
                while shift <= +100 {
                    let mutable d = Decimal {}
                    d.init(nat_one, shift)
                    sink = d.string()
                    shift += 1
                }
            }
            i += 1
        }
    }
}

//x:linkname benchmark_float_string math/big.BenchmarkFloatString
export function benchmark_float_string(mutable b: &testing::B) {
    let mutable x = &FloatValue {}
    for prec in (([uint]) { 1e2, 1e3, 1e4, 1e5 }) {
        x.set_prec(prec).set_rat(new_rat(1, 3))
        b.run(fmt::sprintf("%v", prec), function(mutable b: &testing::B) {
            b.report_allocs()
            {
                let mutable i = 0
                while i < b.n {
                    sink = x.string()
                    i += 1
                }
            }
        })
    }
}

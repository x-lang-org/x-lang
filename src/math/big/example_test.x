// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/example_test.go
module big_test

import fmt
import log
import math
import math.big
import unsafe as _

//go:linkname example_rat_set_string math/big.ExampleRat_SetString
export function example_rat_set_string() {
    let mutable r = &big::Rat {}
    r.set_string("355/113")
    fmt::println(r.float_string(3))
}

//go:linkname example_int_set_string math/big.ExampleInt_SetString
export function example_int_set_string() {
    let mutable i = &big::Int {}
    i.set_string("644", 8)
    fmt::println(i)
}

//go:linkname example_float_set_string math/big.ExampleFloat_SetString
export function example_float_set_string() {
    let mutable f = &big::FloatValue {}
    f.set_string("3.14159")
    fmt::println(f)
}

//go:linkname example_rat_scan math/big.ExampleRat_Scan
export function example_rat_scan() {
    let r = &big::Rat {}
    let (_, err) = fmt::sscan("1.5000", r)
    if err != nil {
        log::println("error scanning value:", err)
    } else {
        fmt::println(r)
    }
}

//go:linkname example_int_scan math/big.ExampleInt_Scan
export function example_int_scan() {
    let i = &big::Int {}
    let (_, err) = fmt::sscan("18446744073709551617", i)
    if err != nil {
        log::println("error scanning value:", err)
    } else {
        fmt::println(i)
    }
}

//go:linkname example_float_scan math/big.ExampleFloat_Scan
export function example_float_scan() {
    let f = &big::FloatValue {}
    let (_, err) = fmt::sscan("1.19282e99", f)
    if err != nil {
        log::println("error scanning value:", err)
    } else {
        fmt::println(f)
    }
}

//go:linkname example_fibonacci math/big.Example_fibonacci
// This example demonstrates how to use big.Int to compute the smallest
// Fibonacci number with 100 decimal digits and to test whether it is prime.
export function example_fibonacci() {
    let mutable a = big::new_int(0)
    let mutable b = big::new_int(1)
    let mutable limit = big::Int {}
    limit.exp(big::new_int(10), big::new_int(99), nil)
    while a.cmp(&limit) < 0 {
        a.add(a, b)
        (a, b) = (b, a)
    }
    fmt::println(a)
    fmt::println(a.probably_prime(20))
}

//go:linkname example_sqrt2 math/big.Example_sqrt2
// This example shows how to use big.Float to compute the square root of 2 with
// a precision of 200 bits, and how to print the result as a decimal number.
export function example_sqrt2() {
    // We'll do computations with 200 bits of precision in the mantissa.
    const PREC = 200
    let steps = math::log2(PREC) as integer
    let two = (&big::FloatValue {}).set_prec(PREC).set_int64(2)
    let half = (&big::FloatValue {}).set_prec(PREC).set_float64(0.5)
    let mutable x = (&big::FloatValue {}).set_prec(PREC).set_int64(1)
    let mutable t = &big::FloatValue {}
    {
        let mutable i = 0
        while i <= steps {
            t.quo(two, x)
            t.add(x, t)
            x.mul(half, t)
            i += 1
        }
    }
    fmt::printf("sqrt(2) = %.50f\n", x)
    t.mul(x, x)
    fmt::printf("error = %e\n", t.sub(two, t))
}

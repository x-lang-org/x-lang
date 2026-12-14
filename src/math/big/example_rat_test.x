// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/example_rat_test.go
module big_test

import fmt
import math.big
import unsafe as _

// Use the classic continued fraction for e
// e = [1; 0, 1, 1, 2, 1, 1, ... 2n, 1, 1, ...]
// i.e., for the nth term, use
// 1          if   n mod 3 != 1
// (n-1)/3 * 2   if   n mod 3 == 1
function recur(n: int64, lim: int64) -> &big::Rat {
    let mutable term = &big::Rat {}
    if n % 3 != 1 {
        term.set_int64(1)
    } else {
        term.set_int64((n - 1) / 3 * 2)
    }
    if n > lim {
        return term
    }
    let frac = (&big::Rat {}).inv(recur(n + 1, lim))
    return term.add(term, frac)
}

//go:linkname example_e_convergents math/big.Example_eConvergents
// This example demonstrates how to use big.Rat to compute the
// first 15 terms in the sequence of rational convergents for
// the constant e (base of natural logarithm).
export function example_e_convergents() {
    {
        let mutable i = 1
        while i <= 15 {
            let mutable r = recur(0, i as int64)
            fmt::printf("%-13s = %s\n", r, r.float_string(8))
            i += 1
        }
    }
}

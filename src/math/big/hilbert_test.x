// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// A little test program and benchmark for rational arithmetics.
// Computes a Hilbert matrix, its inverse, multiplies them
// and verifies that the product is the identity matrix.

// Translated from go1.27.5 src/math/big/hilbert_test.go
module big

import fmt
import testing
import unsafe as _

struct Matrix {
    n: integer,
    m: integer,
    a: [&Rat],
}

function (a: &Matrix).at(i: integer, j: integer) -> &Rat {
    if not (0 <= i and i < a.n and 0 <= j and j < a.m) {
        panic("index out of range")
    }
    return a.a[i * a.m + j]
}

function (mutable a: &Matrix).set(i: integer, j: integer, x: &Rat) {
    if not (0 <= i and i < a.n and 0 <= j and j < a.m) {
        panic("index out of range")
    }
    a.a[i * a.m + j] = x
}

//go:linkname new_matrix math/big.newMatrix
function new_matrix(n: integer, m: integer) -> &Matrix {
    if not (0 <= n and 0 <= m) {
        panic("illegal matrix")
    }
    let mutable a = &Matrix {}
    a.n = n
    a.m = m
    a.a = ([&Rat])::with_length(n * m)
    return a
}

//go:linkname new_unit math/big.newUnit
function new_unit(n: integer) -> &Matrix {
    let mutable a = new_matrix(n, n)
    {
        let mutable i = 0
        while i < n {
            {
                let mutable j = 0
                while j < n {
                    let mutable x = new_rat(0, 1)
                    if i == j {
                        x.set_int64(1)
                    }
                    a.set(i, j, x)
                    j += 1
                }
            }
            i += 1
        }
    }
    return a
}

//go:linkname new_hilbert math/big.newHilbert
function new_hilbert(n: integer) -> &Matrix {
    let mutable a = new_matrix(n, n)
    {
        let mutable i = 0
        while i < n {
            {
                let mutable j = 0
                while j < n {
                    a.set(i, j, new_rat(1, (i + j + 1) as int64))
                    j += 1
                }
            }
            i += 1
        }
    }
    return a
}

//go:linkname new_inverse_hilbert math/big.newInverseHilbert
function new_inverse_hilbert(n: integer) -> &Matrix {
    let mutable a = new_matrix(n, n)
    {
        let mutable i = 0
        while i < n {
            {
                let mutable j = 0
                while j < n {
                    let mutable x1 = (&Rat {}).set_int64((i + j + 1) as int64)
                    let x2 = (&Rat {}).set_int((&Int {}).binomial((n + i) as int64, (n - j - 1) as int64))
                    let x3 = (&Rat {}).set_int((&Int {}).binomial((n + j) as int64, (n - i - 1) as int64))
                    let x4 = (&Rat {}).set_int((&Int {}).binomial((i + j) as int64, i as int64))
                    x1.mul(x1, x2)
                    x1.mul(x1, x3)
                    x1.mul(x1, x4)
                    x1.mul(x1, x4)
                    if (i + j) & 1 != 0 {
                        x1.neg(x1)
                    }
                    a.set(i, j, x1)
                    j += 1
                }
            }
            i += 1
        }
    }
    return a
}

function (mutable a: &Matrix).mul(mutable b: &Matrix) -> &Matrix {
    if a.m != b.n {
        panic("illegal matrix multiply")
    }
    let mutable c = new_matrix(a.n, b.m)
    {
        let mutable i = 0
        while i < c.n {
            {
                let mutable j = 0
                while j < c.m {
                    let mutable x = new_rat(0, 1)
                    {
                        let mutable k = 0
                        while k < a.m {
                            x.add(x, (&Rat {}).mul(a.at(i, k), b.at(k, j)))
                            k += 1
                        }
                    }
                    c.set(i, j, x)
                    j += 1
                }
            }
            i += 1
        }
    }
    return c
}

function (mutable a: &Matrix).eql(mutable b: &Matrix) -> boolean {
    if a.n != b.n or a.m != b.m {
        return false
    }
    {
        let mutable i = 0
        while i < a.n {
            {
                let mutable j = 0
                while j < a.m {
                    if a.at(i, j).cmp(b.at(i, j)) != 0 {
                        return false
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    return true
}

export function (mutable a: &Matrix).string() -> string {
    let mutable s = ""
    {
        let mutable i = 0
        while i < a.n {
            {
                let mutable j = 0
                while j < a.m {
                    s += fmt::sprintf("\t%s", a.at(i, j))
                    j += 1
                }
            }
            s += "\n"
            i += 1
        }
    }
    return s
}

//go:linkname do_hilbert math/big.doHilbert
function do_hilbert(mutable t: &testing::T, n: integer) {
    let mutable a = new_hilbert(n)
    let b = new_inverse_hilbert(n)
    let i = new_unit(n)
    let mutable ab = a.mul(b)
    if not ab.eql(i) {
        if t == nil {
            panic("Hilbert failed")
        }
        t.errorf("a   = %s\n", a)
        t.errorf("b   = %s\n", b)
        t.errorf("a*b = %s\n", ab)
        t.errorf("I   = %s\n", i)
    }
}

//go:linkname test_hilbert math/big.TestHilbert
export function test_hilbert(t: &testing::T) {
    do_hilbert(t, 10)
}

//go:linkname benchmark_hilbert math/big.BenchmarkHilbert
export function benchmark_hilbert(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            do_hilbert(nil, 10)
            i += 1
        }
    }
}

// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// WARNING: GENERATED FILE - DO NOT MODIFY MANUALLY!
// (To generate, in go/types directory: go test -run=Hilbert -H=2 -out="h2.src")
// This program tests arbitrary precision constant arithmetic
// by generating the constant elements of a Hilbert matrix H,
// its inverse I, and the product P = H*I. The product should
// be the identity matrix.

// X 0.0.1 — test/fixedbugs/issue6866.x
module main

function main() {
    if not OK {
        print()
        return
    }
}

const H0_0 = 1

const H0_1 = 1/2

const H1_0 = 1/2

const H1_1 = 1/3

const I0_0 = +1 * B2_1 * B2_1 * B0_0 * B0_0

const I0_1 = -2 * B2_0 * B3_1 * B1_0 * B1_0

const I1_0 = -2 * B3_1 * B2_0 * B1_1 * B1_1

const I1_1 = +3 * B3_0 * B3_0 * B2_1 * B2_1

const P0_0 = H0_0 * I0_0 + H0_1 * I1_0

const P0_1 = H0_0 * I0_1 + H0_1 * I1_1

const P1_0 = H1_0 * I0_0 + H1_1 * I1_0

const P1_1 = H1_0 * I0_1 + H1_1 * I1_1

// Verify that product is identity matrix
const OK = P0_0 == 1 and P0_1 == 0 and P1_0 == 0 and P1_1 == 1 and true

function print() {
    println(P0_0, P0_1)
    println(P1_0, P1_1)
}

const B0_0 = F0 / (F0 * F0)

const B1_0 = F1 / (F0 * F1)

const B1_1 = F1 / (F1 * F0)

const B2_0 = F2 / (F0 * F2)

const B2_1 = F2 / (F1 * F1)

const B2_2 = F2 / (F2 * F0)

const B3_0 = F3 / (F0 * F3)

const B3_1 = F3 / (F1 * F2)

const B3_2 = F3 / (F2 * F1)

const B3_3 = F3 / (F3 * F0)

const F0 = 1

const F1 = 1

const F2 = F1 * 2

const F3 = F2 * 3

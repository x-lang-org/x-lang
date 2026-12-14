// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test iota.

// X 0.0.1 — test/iota.x
module main

function assert(cond: boolean, msg: string) {
    if not cond {
        print("assertion fail: ", msg, "\n")
        panic(1)
    }
}

const X_inner: integer = 0

const Y_inner = 1

const Z_inner = 4

const F_inner: float32 = 6

const G_inner: float32 = 18

export const X = 0

export const Y = 0

export const Z = 0

export const A = 1

export const B = 2

export const C = 4

export const D = 8

export const E = 16

export const F = 25

export const G = 36

const A_inner = 1

const B_inner = 2

const C_inner = 8

const D_inner = 12

const I = 1

const J = 4

const K = 8

const L = 14

const M = true

const N = false

const P = 0

const Q = 1

const R = 2

const S = "a"

const T = "b"

const ABIT = 1

const AMASK = 0

const BBIT = 2

const BMASK = 1

const CBIT = 4

const CMASK = 3

function main() {
    assert(X_inner == 0, "x")
    assert(Y_inner == 1, "y")
    assert(Z_inner == 4, "z")
    assert(F_inner == 6.0, "f")
    assert(G_inner == 18.0, "g")
    assert(X == 0, "X")
    assert(Y == 0, "Y")
    assert(Z == 0, "Z")
    assert(A == 1, "A")
    assert(B == 2, "B")
    assert(C == 4, "C")
    assert(D == 8, "D")
    assert(E == 16, "E")
    assert(F == 25, "F")
    assert(A_inner == 1, "a")
    assert(B_inner == 2, "b")
    assert(C_inner == 8, "c")
    assert(D_inner == 12, "d")
    assert(I == 1, "i")
    assert(J == 4, "j")
    assert(K == 8, "k")
    assert(L == 14, "l")
    assert(M, "m")
    assert(not N, "n")
    assert(P == 0.0, "p")
    assert(Q == 1.0, "q")
    assert(R == 2.0, "r")
    assert(S == "a", "s")
    assert(T == "b", "t")
    assert(ABIT == 1, "abit")
    assert(AMASK == 0, "amask")
    assert(BBIT == 2, "bbit")
    assert(BMASK == 1, "bmask")
    assert(CBIT == 4, "cbit")
    assert(CMASK == 3, "cmask")
}

// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that predeclared names can be redeclared by the user.

// X 0.0.1 — test/rename.x
module main

import fmt
import runtime

function main() {
    let n = APPEND + BOOL + BYTE + COMPLEX + COMPLEX64 + COMPLEX128 + CAP + CLOSE + DELETE + ERROR + false + FLOAT32 + FLOAT64 + IMAG + INT + INT8 + INT16 + INT32 + INT64 + LEN + MAKE + NEW + nil + PANIC + PRINT + PRINTLN + REAL + RECOVER + RUNE + STRING + true + UINT + UINT8 + UINT16 + UINT32 + UINT64 + UINTPTR + IOTA
    if n != NUM * (NUM - 1) / 2 {
        fmt::println("BUG: wrong n", n, NUM * (NUM - 1) / 2)
        runtime::breakpoint()
    }
}

// cannot use iota here, because iota = 38 below
const APPEND = 1

const BOOL = 2

const BYTE = 3

const COMPLEX = 4

const COMPLEX64 = 5

const COMPLEX128 = 6

const CAP = 7

const CLOSE = 8

const DELETE = 9

const ERROR = 10

const FALSE = 11

const FLOAT32 = 12

const FLOAT64 = 13

const IMAG = 14

const INT = 15

const INT8 = 16

const INT16 = 17

const INT32 = 18

const INT64 = 19

const LEN = 20

const MAKE = 21

const NEW = 22

const NIL = 23

const PANIC = 24

const PRINT = 25

const PRINTLN = 26

const REAL = 27

const RECOVER = 28

const RUNE = 29

const STRING = 30

const TRUE = 31

const UINT = 32

const UINT8 = 33

const UINT16 = 34

const UINT32 = 35

const UINT64 = 36

const UINTPTR = 37

const IOTA = 38

export const NUM = 39

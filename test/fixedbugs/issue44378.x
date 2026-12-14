// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test case caused a panic in the compiler's DWARF gen code.
// Note to future maintainers of this code:
//
//    ** Do NOT run gofmt when editing this file **
//
// In order for the buggy behavior to be triggered in the compiler,
// we need to have a the function of interest all on one gigantic line.

// X 0.0.1 — test/fixedbugs/issue44378.x
module a

export interface O {}

export type IO = integer

export type OS = integer

export struct A {
    x: integer,
}

// original versions of the two function
export function (mutable p: &A).uo(o: O) {
    p.r(o, o)
}

function (mutable p: &A).r(o1: O, o2: O) {
    when o1 is {
        &IO as x => {
            p.x = (*x) as integer
        }
        &OS as x => {
            p.x = (*x + 2) as integer
        }
    }
}

// see note above about the importance of all this code winding up on one line.
let mutable myverylongname0123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789012345678901234567890123456789: integer

export function (mutable p: &A).uo2(o: O) {
    p.r2(o, o)
}

function (mutable p: &A).r2(o1: O, o2: O) {
    when o1 is {
        &IO as x => {
            p.x = (*x) as integer
        }
        &OS as x => {
            p.x = (*x + 2) as integer
        }
    }
}

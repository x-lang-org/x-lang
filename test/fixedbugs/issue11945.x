// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue11945.x
module main

import fmt

// same as above, but exported for #43891
export const REAL0 = 0.real()

export const IMAG0 = 0.imag()

let tests: [struct { code: string, got: any, want: any }] = [
    struct { code: string, got: any, want: any } { code: "real(1)", got: 1.real(), want: 1.0 },
    struct { code: string, got: any, want: any } { code: "real('a')", got: 'a'.real(), want: 'a' as float },
    struct { code: string, got: any, want: any } { code: "real(2.0)", got: 2.0.real(), want: 2.0 },
    struct { code: string, got: any, want: any } { code: "real(3.2i)", got: 3.2i.real(), want: 0.0 },
    struct { code: string, got: any, want: any } { code: "imag(1)", got: 1.imag(), want: 0.0 },
    struct { code: string, got: any, want: any } { code: "imag('a')", got: 'a'.imag(), want: 0.0 },
    struct { code: string, got: any, want: any } { code: "imag(2.1 + 3.1i)", got: (2.1 + 3.1i).imag(), want: 3.1 },
    struct { code: string, got: any, want: any } { code: "imag(3i)", got: 3i.imag(), want: 3.0 }
]

function main() {
    for test in tests {
        if test.got != test.want {
            panic(fmt::sprintf("%s: %v (%T) != %v (%T)", test.code, test.got, test.got, test.want, test.want))
        }
    }
}

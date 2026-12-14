// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file
// Test that structures pack densely, according to the alignment of the largest field.

// X 0.0.1 — test/fixedbugs/bug260.x
module main

import fmt
import os
import strconv

export struct T1 {
    x: uint8,
}

export struct T2 {
    x: uint16,
}

export struct T4 {
    x: uint32,
}

function main() {
    let report = os::args.length() > 1
    let mutable status = 0
    let mutable b1: [T1; 10] = ([T1; 10])::zero()
    let (mutable a0, _) = strconv::parse_uint(fmt::sprintf("%p", &b1[0])[2..], 16, 64)
    let (mutable a1, _) = strconv::parse_uint(fmt::sprintf("%p", &b1[1])[2..], 16, 64)
    if a1 != a0 + 1 {
        fmt::println("FAIL")
        if report {
            fmt::println("alignment should be 1, is", a1 - a0)
        }
        status = 1
    }
    let mutable b2: [T2; 10] = ([T2; 10])::zero()
    (a0, _) = strconv::parse_uint(fmt::sprintf("%p", &b2[0])[2..], 16, 64)
    (a1, _) = strconv::parse_uint(fmt::sprintf("%p", &b2[1])[2..], 16, 64)
    if a1 != a0 + 2 {
        if status == 0 {
            fmt::println("FAIL")
            status = 1
        }
        if report {
            fmt::println("alignment should be 2, is", a1 - a0)
        }
    }
    let mutable b4: [T4; 10] = ([T4; 10])::zero()
    (a0, _) = strconv::parse_uint(fmt::sprintf("%p", &b4[0])[2..], 16, 64)
    (a1, _) = strconv::parse_uint(fmt::sprintf("%p", &b4[1])[2..], 16, 64)
    if a1 != a0 + 4 {
        if status == 0 {
            fmt::println("FAIL")
            status = 1
        }
        if report {
            fmt::println("alignment should be 4, is", a1 - a0)
        }
    }
    os::exit(status)
}

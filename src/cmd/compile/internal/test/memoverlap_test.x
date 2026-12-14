// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/memoverlap_test.go
module test

import testing

const ARR_FOO_SIZE = 96

type ArrFoo = [integer; ARR_FOO_SIZE]

//go:noinline
function bad_copy(dst: [integer], src: [integer]) {
    let mutable p = dst[..<ARR_FOO_SIZE] as &[integer; ARR_FOO_SIZE]
    let q = src[..<ARR_FOO_SIZE] as &[integer; ARR_FOO_SIZE]
    *p = (*q) as ArrFoo
}

//go:noinline
function good_copy(dst: [integer], src: [integer]) {
    let mutable p = dst[..<ARR_FOO_SIZE] as &[integer; ARR_FOO_SIZE]
    let q = src[..<ARR_FOO_SIZE] as &[integer; ARR_FOO_SIZE]
    *p = *q
}

export function test_overlaped_move_with_noop_i_conv(mutable t: &testing::T) {
    let mutable h1 = ([integer])::with_length(ARR_FOO_SIZE + 1)
    let mutable h2 = ([integer])::with_length(ARR_FOO_SIZE + 1)
    for i in 0..<ARR_FOO_SIZE + 1 {
        h1[i] = i
        h2[i] = i
    }
    bad_copy(h1[1..], h1[..<ARR_FOO_SIZE])
    good_copy(h2[1..], h2[..<ARR_FOO_SIZE])
    for i in 0..<ARR_FOO_SIZE + 1 {
        if h1[i] != h2[i] {
            t.errorf("h1 and h2 differ at index %d, expect them to be the same", i)
        }
    }
}

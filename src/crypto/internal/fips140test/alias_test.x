// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/alias_test.go
module fipstest

import crypto.internal.fips140.alias
import testing

let mutable a: [byte; 100] = ([byte; 100])::zero()

let mutable b: [byte; 100] = ([byte; 100])::zero()

let aliasing_tests: [struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean }] = [struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..],
    y: b[..],
    any_overlap: false,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..],
    y: b[..<0],
    any_overlap: false,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..],
    y: b[..<50],
    any_overlap: false,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[40..<50],
    y: a[50..<60],
    any_overlap: false,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[40..<50],
    y: a[60..<70],
    any_overlap: false,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..<51],
    y: a[50..],
    any_overlap: true,
    inexact_overlap: true,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..],
    y: a[..],
    any_overlap: true,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..<50],
    y: a[..<60],
    any_overlap: true,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..],
    y: nil,
    any_overlap: false,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: nil,
    y: nil,
    any_overlap: false,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..],
    y: a[..<0],
    any_overlap: false,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..<10],
    y: a[..<10].with_max_capacity(20),
    any_overlap: true,
    inexact_overlap: false,
}, struct { x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean } {
    x: a[..<10],
    y: a[5..<10].with_max_capacity(20),
    any_overlap: true,
    inexact_overlap: true,
}]

function test_aliasing_inner(mutable t: &testing::T, i: integer, x: [byte], y: [byte], any_overlap: boolean, inexact_overlap: boolean) {
    let any_val = alias::any_overlap(x, y)
    if any_val != any_overlap {
        t.common.errorf("%d: wrong AnyOverlap result, expected %v, got %v", i, any_overlap, any_val)
    }
    let inexact = alias::inexact_overlap(x, y)
    if inexact != inexact_overlap {
        t.common.errorf("%d: wrong InexactOverlap result, expected %v, got %v", i, inexact_overlap, any_val)
    }
}

export function test_aliasing(t: &testing::T) {
    for (i, tt) in aliasing_tests {
        test_aliasing_inner(t, i, tt.x, tt.y, tt.any_overlap, tt.inexact_overlap)
        test_aliasing_inner(t, i, tt.y, tt.x, tt.any_overlap, tt.inexact_overlap)
    }
}

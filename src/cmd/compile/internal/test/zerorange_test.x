// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/zerorange_test.go
module test

import testing

let mutable glob = 3

let mutable globp: &int64 = nil

export function test_zero_range(t: &testing::T) {
    test_zero_range8(t)
    test_zero_range16(t)
    test_zero_range32(t)
    test_zero_range64(t)
    test_zero_range136(t)
}

function test_zero_range8(t: &testing::T) -> int64 {
    let mutable r: int64 = 0
    defer function() {
        glob = 4
    }()
    globp = &r
    return r
}

function test_zero_range16(t: &testing::T) -> (int64, int64) {
    let mutable r: int64 = 0
    let mutable s: int64 = 0
    defer function() {
        glob = 4
    }()
    globp = &r
    globp = &s
    return (r, s)
}

function test_zero_range32(t: &testing::T) -> (int64, int64, int64, int64) {
    let mutable r: int64 = 0
    let mutable s: int64 = 0
    let mutable t2: int64 = 0
    let mutable u: int64 = 0
    defer function() {
        glob = 4
    }()
    globp = &r
    globp = &s
    globp = &t2
    globp = &u
    return (r, s, t2, u)
}

function test_zero_range64(t: &testing::T) -> (int64, int64, int64, int64, int64, int64, int64, int64) {
    let mutable r: int64 = 0
    let mutable s: int64 = 0
    let mutable t2: int64 = 0
    let mutable u: int64 = 0
    let mutable v: int64 = 0
    let mutable w: int64 = 0
    let mutable x: int64 = 0
    let mutable y: int64 = 0
    defer function() {
        glob = 4
    }()
    globp = &r
    globp = &s
    globp = &t2
    globp = &u
    globp = &v
    globp = &w
    globp = &x
    globp = &y
    return (r, s, t2, u, v, w, x, y)
}

function test_zero_range136(t: &testing::T) -> (int64, int64, int64, int64, int64, int64, int64, int64, int64, int64, int64, int64, int64, int64, int64, int64, int64) {
    let mutable r: int64 = 0
    let mutable s: int64 = 0
    let mutable t2: int64 = 0
    let mutable u: int64 = 0
    let mutable v: int64 = 0
    let mutable w: int64 = 0
    let mutable x: int64 = 0
    let mutable y: int64 = 0
    let mutable r1: int64 = 0
    let mutable s1: int64 = 0
    let mutable t1: int64 = 0
    let mutable u1: int64 = 0
    let mutable v1: int64 = 0
    let mutable w1: int64 = 0
    let mutable x1: int64 = 0
    let mutable y1: int64 = 0
    let mutable z1: int64 = 0
    defer function() {
        glob = 4
    }()
    globp = &r
    globp = &s
    globp = &t2
    globp = &u
    globp = &v
    globp = &w
    globp = &x
    globp = &y
    globp = &r1
    globp = &s1
    globp = &t1
    globp = &u1
    globp = &v1
    globp = &w1
    globp = &x1
    globp = &y1
    globp = &z1
    return (r, s, t2, u, v, w, x, y, r1, s1, t1, u1, v1, w1, x1, y1, z1)
}

export struct S {
    x: [uint64; 2],
    p: &uint64,
    y: [uint64; 2],
    q: uint64,
}

export struct M {
    x: [uint64; 8],
    p: &uint64,
    y: [uint64; 8],
    q: uint64,
}

export struct L {
    x: [uint64; 4096],
    p: &uint64,
    y: [uint64; 4096],
    q: uint64,
}

//go:noinline
function trigger_zerorange_large(mutable f: uint64, g: uint64, h: uint64) -> uint64 {
    let mutable rv0: uint64 = 0
    let ll = L { p: &f }
    let da = f
    rv0 = f + g + h
    defer function(dl: L, i: uint64) {
        rv0 += dl.q + i
    }(ll, da)
    return rv0
}

//go:noinline
function trigger_zerorange_medium(mutable f: uint64, g: uint64, h: uint64) -> uint64 {
    let mutable rv0: uint64 = 0
    let ll = M { p: &f }
    rv0 = f + g + h
    defer function(dm: M, i: uint64) {
        rv0 += dm.q + i
    }(ll, f)
    return rv0
}

//go:noinline
function trigger_zerorange_small(mutable f: uint64, g: uint64, h: uint64) -> uint64 {
    let mutable rv0: uint64 = 0
    let ll = S { p: &f }
    rv0 = f + g + h
    defer function(ds: S, i: uint64) {
        rv0 += ds.q + i
    }(ll, f)
    return rv0
}

// This test was created as a follow up to issue #45372, to help
// improve coverage of the compiler's arch-specific "zerorange"
// function, which is invoked to zero out ambiguously live portions of
// the stack frame in certain specific circumstances.
// In the current compiler implementation, for zerorange to be
// invoked, we need to have an ambiguously live variable that needs
// zeroing. One way to trigger this is to have a function with an
// open-coded defer, where the opendefer function has an argument that
// contains a pointer (this is what's used below).
// At the moment this test doesn't do any specific checking for
// code sequence, or verification that things were properly set to zero,
// this seems as though it would be too tricky and would result
// in a "brittle" test.
// The small/medium/large scenarios below are inspired by the amd64
// implementation of zerorange, which generates different code
// depending on the size of the thing that needs to be zeroed out
// (I've verified at the time of the writing of this test that it
// exercises the various cases).
export function test_zerorange45372(mutable t: &testing::T) {
    {
        let r = trigger_zerorange_large(101, 303, 505)
        if r != 1010 {
            t.common.errorf("large: wanted %d got %d", 1010, r)
        }
    }
    {
        let r = trigger_zerorange_medium(101, 303, 505)
        if r != 1010 {
            t.common.errorf("medium: wanted %d got %d", 1010, r)
        }
    }
    {
        let r = trigger_zerorange_small(101, 303, 505)
        if r != 1010 {
            t.common.errorf("small: wanted %d got %d", 1010, r)
        }
    }
}

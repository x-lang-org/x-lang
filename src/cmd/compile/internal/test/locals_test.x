// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/locals_test.go
module test

import sync.atomic
import testing

function locals() {
    let mutable x: int64 = 0
    let mutable y: int32 = 0
    let mutable z: int16 = 0
    let mutable w: int8 = 0
    sink64 = &x
    sink32 = &y
    sink16 = &z
    sink8 = &w
}

//go:noinline
function args(mutable x: int64, mutable y: int32, mutable z: int16, mutable w: int8) {
    sink64 = &x
    sink32 = &y
    sink16 = &z
    sink8 = &w
}

//go:noinline
function half(mutable x: int64, mutable y: int16) {
    let mutable z: int32 = 0
    let mutable w: int8 = 0
    sink64 = &x
    sink16 = &y
    sink32 = &z
    sink8 = &w
}

//go:noinline
function closure() -> () -> unit {
    let mutable x: int64 = 0
    let mutable y: int32 = 0
    let mutable z: int16 = 0
    let mutable w: int8 = 0
    (_, _, _, _) = (x, y, z, w)
    return function() {
        x = 1
        y = 2
        z = 3
        w = 4
    }
}

//go:noinline
function atomic_fn() {
    let mutable x: int32 = 0
    let mutable y: int64 = 0
    let mutable z: int16 = 0
    let mutable w: int8 = 0
    sink32 = &x
    sink64 = &y
    sink16 = &z
    sink8 = &w
    atomic::store_int64(&y, 7)
}

let mutable sink64: &int64 = nil

let mutable sink32: &int32 = nil

let mutable sink16: &int16 = nil

let mutable sink8: &int8 = nil

export function test_local_allocations(mutable t: &testing::T) {
    struct Test {
        name: string,
        f: () -> unit,
        want: integer,
    }
    for tst in [Test { name: "locals", f: locals, want: 1 }, Test { name: "args", f: function() {
        args(1, 2, 3, 4)
    }, want: 1 }, Test { name: "half", f: function() {
        half(1, 2)
    }, want: 1 }, Test { name: "closure", f: function() {
        _ = closure()
    }, want: 2 }, Test { name: "atomic", f: atomic_fn, want: 1 }] {
        let allocs = testing::allocs_per_run(100, tst.f)
        if allocs != tst.want as float {
            t.common.errorf("test %s uses %v allocs, want %d", tst.name, allocs, tst.want)
        }
    }
}

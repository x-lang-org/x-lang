// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.arenas

// Translated from go1.27.5 src/arena/arena_test.go
module arena_test

import arena
import testing

export struct T1 {
    n: integer,
}

export type T2 = [byte; 1 << 20]

export function test_smoke(mutable t: &testing::T) {
    let mutable a = arena::new_arena()
    defer a.free()
    let mutable tt = arena::new<T1>(a)
    tt.n = 1
    let mutable ts = arena::make_slice<T1>(a, 99, 100)
    if ts.length() != 99 {
        t.errorf("Slice() len = %d, want 99", ts.length())
    }
    if ts.capacity() != 100 {
        t.errorf("Slice() cap = %d, want 100", ts.capacity())
    }
    ts[1].n = 42
}

export function test_smoke_large(t: &testing::T) {
    let mutable a = arena::new_arena()
    defer a.free()
    {
        let mutable i = 0
        while i < 10 * 64 {
            _ = arena::new<T2>(a)
            i += 1
        }
    }
}

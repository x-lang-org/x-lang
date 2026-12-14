// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/internal/buffer/buffer_test.go
module buffer

import internal.race
import internal.testenv
import testing

export function test(mutable t: &testing::T) {
    let mutable b = new()
    defer b.free()
    b.write_string("hello")
    b.write_byte(',')
    b.write(" world" as [byte])
    let got = b.string()
    let want = "hello, world"
    if got != want {
        t.common.errorf("got %q, want %q", got, want)
    }
}

export function test_alloc(mutable t: &testing::T) {
    if race::ENABLED {
        t.common.skip("skipping test in race mode")
    }
    testenv::skip_if_optimization_off(t)
    let got = testing::allocs_per_run(5, function() {
        let mutable b = new()
        defer b.free()
        b.write_string("not 1K worth of bytes")
    }) as integer
    if got != 0 {
        t.common.errorf("got %d allocs, want 0", got)
    }
}

// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/log/slog/attr_test.go
module slog

import internal.asan
import internal.testenv
import testing
import time as time_pkg

export function test_attr_no_alloc(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("test allocates with -asan")
    }
    testenv::skip_if_optimization_off(t)
    let mutable i: int64 = 0
    let mutable u: uint64 = 0
    let mutable f: float = 0.0
    let mutable b: boolean = false
    let mutable s: string = ""
    let mutable x: any = nil
    let p = &i
    let mutable d: time_pkg::Duration = 0
    let a = testing::allocs_per_run(5, function() {
        i = int64_val("key", 1).value.int64()
        u = uint64_val("key", 1).value.uint64()
        f = float64_val("key", 1).value.float64()
        b = bool_val("key", true).value.bool()
        s = string_val("key", "foo").value.string()
        d = duration("key", d).value.duration()
        x = any_val("key", p).value.any()
    }) as integer
    if a != 0 {
        t.errorf("got %d allocs, want zero", a)
    }
    _ = u
    _ = f
    _ = b
    _ = s
    _ = x
}

export function benchmark_attr_string(mutable b: &testing::B) {
    let mutable is: string = ""
    let mutable u: string = ""
    let mutable f: string = ""
    let mutable bn: string = ""
    let mutable s: string = ""
    let mutable x: string = ""
    let mutable ds: string = ""
    let p = &is
    let d: time_pkg::Duration = 0
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            is = int64_val("key", 1).string()
            u = uint64_val("key", 1).string()
            f = float64_val("key", 1).string()
            bn = bool_val("key", true).string()
            s = string_val("key", "foo").string()
            ds = duration("key", d).string()
            x = any_val("key", p).string()
            i += 1
        }
    }
    _ = u
    _ = f
    _ = bn
    _ = s
    _ = x
    _ = ds
    _ = p
}

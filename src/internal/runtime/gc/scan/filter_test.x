// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/gc/scan/filter_test.go
module scan_test

import internal.runtime.gc.scan
import testing
import unsafe as _

//go:linkname test_filter_nil internal/runtime/gc/scan.TestFilterNil
export function test_filter_nil(t: &testing::T) {
    run_test_filter_nil(t, scan::filter_nil)
}

//go:linkname run_test_filter_nil internal/runtime/gc/scan.runTestFilterNil
function run_test_filter_nil(mutable t: &testing::T, filter_nil: (&uintptr, int32) -> int32) {
    t.run("empty", function(t: &testing::T) {
        test_filter_nil_inner(t, [], [], filter_nil)
    })
    t.run("one", function(t: &testing::T) {
        test_filter_nil_inner(t, [4], [4], filter_nil)
    })
    t.run("elimOne", function(t: &testing::T) {
        test_filter_nil_inner(t, [0], [], filter_nil)
    })
    t.run("oneElimBegin", function(t: &testing::T) {
        test_filter_nil_inner(t, [0, 4], [4], filter_nil)
    })
    t.run("oneElimEnd", function(t: &testing::T) {
        test_filter_nil_inner(t, [4, 0], [4], filter_nil)
    })
    t.run("oneElimMultiBegin", function(t: &testing::T) {
        test_filter_nil_inner(t, [0, 0, 0, 4], [4], filter_nil)
    })
    t.run("oneElimMultiEnd", function(t: &testing::T) {
        test_filter_nil_inner(t, [4, 0, 0, 0], [4], filter_nil)
    })
    t.run("oneElimMulti", function(t: &testing::T) {
        test_filter_nil_inner(t, [0, 0, 0, 4, 0], [4], filter_nil)
    })
    t.run("two", function(t: &testing::T) {
        test_filter_nil_inner(t, [5, 12], [5, 12], filter_nil)
    })
    t.run("twoElimBegin", function(t: &testing::T) {
        test_filter_nil_inner(t, [0, 5, 12], [5, 12], filter_nil)
    })
    t.run("twoElimMid", function(t: &testing::T) {
        test_filter_nil_inner(t, [5, 0, 12], [5, 12], filter_nil)
    })
    t.run("twoElimEnd", function(t: &testing::T) {
        test_filter_nil_inner(t, [5, 12, 0], [5, 12], filter_nil)
    })
    t.run("twoElimMulti", function(t: &testing::T) {
        test_filter_nil_inner(t, [0, 5, 0, 12, 0], [5, 12], filter_nil)
    })
    t.run("Multi", function(t: &testing::T) {
        test_filter_nil_inner(t, [1, 5, 5, 0, 0, 0, 12, 0, 121, 5, 0], [1, 5, 5, 12, 121, 5], filter_nil)
    })
}

//go:linkname test_filter_nil_inner internal/runtime/gc/scan.testFilterNil
function test_filter_nil_inner(mutable t: &testing::T, mutable buf: [uintptr], want: [uintptr], filter_nil: (&uintptr, int32) -> int32) {
    let mutable bufp: &uintptr = nil
    if buf.length() != 0 {
        bufp = &buf[0]
    }
    let n = filter_nil(bufp, buf.length() as int32)
    if n > buf.length() as int32 {
        t.errorf("bogus new length returned: %d > %d", n, buf.length())
        return
    }
    buf = buf[..<n]
    if buf.length() != want.length() {
        t.errorf("lengths differ: got %d, want %d", buf.length(), want.length())
    }
    let mutable want_map = ({uintptr: integer})::new()
    let mutable got_map = ({uintptr: integer})::new()
    for p in want {
        want_map[p] += 1
    }
    for p in buf {
        got_map[p] += 1
    }
    for (p, n_want) in want_map {
        {
            let (n_got, ok) = got_map[p]
            if not ok {
                t.errorf("want %d, but missing from output", p)
            } else if n_got != n_want {
                t.errorf("want %d copies of %d, but got %d", n_want, p, n_got)
            }
        }
    }
    for p in got_map.keys() {
        {
            let (_, ok) = want_map[p]
            if not ok {
                t.errorf("got %d, but didn't want it", p)
            }
        }
    }
    t.logf("got:  %v", buf)
    t.logf("want: %v", want)
}

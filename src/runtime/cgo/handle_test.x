// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/cgo/handle_test.go
module cgo

import reflect
import testing
import unsafe as _

//go:linkname test_handle runtime/cgo.TestHandle
export function test_handle(mutable t: &testing::T) {
    let mutable v = 42
    let tests: [struct { v1: any, v2: any }] = [struct { v1: any, v2: any } { v1: v, v2: v }, struct { v1: any, v2: any } { v1: &v, v2: &v }, struct { v1: any, v2: any } { v1: nil, v2: nil }]
    for tt in tests {
        let h1 = new_handle(tt.v1)
        let h2 = new_handle(tt.v2)
        if h1 as uintptr == 0 or h2 as uintptr == 0 {
            t.fatalf("NewHandle returns zero")
        }
        if h1 as uintptr == h2 as uintptr {
            t.fatalf("Duplicated Go values should have different handles, but got equal")
        }
        let h1v = h1.value()
        let h2v = h2.value()
        if not reflect::deep_equal(h1v, h2v) or not reflect::deep_equal(h1v, tt.v1) {
            t.fatalf("Value of a Handle got wrong, got %+v %+v, want %+v", h1v, h2v, tt.v1)
        }
        h1.delete()
        h2.delete()
    }
    let mutable siz = 0
    handles.range(function(k: any, v: any) -> boolean {
        siz += 1
        return true
    })
    if siz != 0 {
        t.fatalf("handles are not cleared, got %d, want %d", siz, 0)
    }
}

//go:linkname test_invalid_handle runtime/cgo.TestInvalidHandle
export function test_invalid_handle(mutable t: &testing::T) {
    t.run("zero", function(mutable t: &testing::T) {
        let h = 0 as Handle
        defer function() {
            {
                let r = recover()
                if r != nil {
                    return
                }
            }
            t.fatalf("Delete of zero handle did not trigger a panic")
        }()
        h.delete()
    })
    t.run("invalid", function(mutable t: &testing::T) {
        let h = new_handle(42)
        defer function() {
            {
                let r = recover()
                if r != nil {
                    h.delete()
                    return
                }
            }
            t.fatalf("Invalid handle did not trigger a panic")
        }()
        ((h + 1) as Handle).delete()
    })
}

//go:linkname benchmark_handle runtime/cgo.BenchmarkHandle
export function benchmark_handle(mutable b: &testing::B) {
    b.run("non-concurrent", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                let h = new_handle(i)
                _ = h.value()
                h.delete()
                i += 1
            }
        }
    })
    b.run("concurrent", function(mutable b: &testing::B) {
        b.run_parallel(function(mutable pb: &testing::PB) {
            let v: integer = 0
            while pb.next() {
                let h = new_handle(v)
                _ = h.value()
                h.delete()
            }
        })
    })
}

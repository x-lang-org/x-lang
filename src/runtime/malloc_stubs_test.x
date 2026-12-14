// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/malloc_stubs_test.go
module runtime_test

import internal.abi
import runtime
import testing
import unsafe as _

const SIZE_ = 0

//go:linkname benchmark_stub_tiny runtime.benchmarkStubTiny
function benchmark_stub_tiny(mutable b: &testing::B) {
    const SIZE = SIZE_
    struct S {
        v: [byte; SIZE],
    }
    b.run("kind=new", function(mutable b: &testing::B) {
        while b.loop() {
            runtime::escape(&S {})
        }
    })
    let typ = abi::type_of(S {})
    b.run("kind=mallocgc", function(mutable b: &testing::B) {
        while b.loop() {
            runtime::escape(runtime::malloc_gc(SIZE, typ, false))
        }
    })
}

const NOSCAN_ = false

//go:linkname benchmark_stub runtime.benchmarkStub
function benchmark_stub(mutable b: &testing::B) {
    const SIZE = SIZE_
    b.run("kind=new", function(mutable b: &testing::B) {
        while b.loop() {
            if NOSCAN_ {
                runtime::escape(&struct { v: [uint64; SIZE / 8] } {})
            }
            if not NOSCAN_ {
                runtime::escape(&struct { v: [&uint64; SIZE / 8] } {})
            }
        }
    })
    let mutable typ: &abi::Type = nil
    if NOSCAN_ {
        typ = abi::type_of(struct { v: [uint64; SIZE / 8] } {})
    }
    if not NOSCAN_ {
        typ = abi::type_of(struct { v: [&uint64; SIZE / 8] } {})
    }
    b.run("kind=mallocgc", function(mutable b: &testing::B) {
        while b.loop() {
            runtime::escape(runtime::malloc_gc(SIZE, typ, true))
        }
    })
}

//go:linkname benchmark_scan_slice_stub runtime.benchmarkScanSliceStub
function benchmark_scan_slice_stub(mutable b: &testing::B) {
    const SIZE = SIZE_
    while b.loop() {
        runtime::escape(([&uint64])::with_length(SIZE / 8))
    }
}

// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/malloc_stubs_test.x
module runtime_test

import internal.abi
import runtime
import testing

const SIZE_ = 0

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

function benchmark_scan_slice_stub(mutable b: &testing::B) {
    const SIZE = SIZE_
    while b.loop() {
        runtime::escape(([&uint64])::with_length(SIZE / 8))
    }
}

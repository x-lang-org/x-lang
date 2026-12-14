// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.runtimesecret && (arm64 || amd64) && linux

// X 0.0.1 — src/runtime/secret/alloc_test.x
module secret_test

import runtime
import runtime.secret
import testing
import unsafe as _

//x:linkname test_interleaved_alloc_frees runtime/secret.TestInterleavedAllocFrees
export function test_interleaved_alloc_frees(t: &testing::T) {
    // Interleave heap objects that are kept alive beyond secret.Do
    // with heap objects that do not live past secret.Do.
    // The intent is for the clearing of one object (with the wrong size)
    // to clobber the type header of the next slot. If the GC sees a nil type header
    // when it expects to find one, it can throw.
    struct T {
        p: &integer,
        x: [byte; 1024],
    }
    for _ in 0..<10 {
        let mutable s: [&T] = nil
        secret::do(function() {
            for i in 0..<100 {
                let t = &T {}
                if i % 2 == 0 {
                    s = s.appending(t)
                }
            }
        })
        runtime::gc()
        runtime::gc()
        runtime::keep_alive(s)
    }
}

// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/panicnil_test.x
module runtime_test

import reflect
import runtime
import runtime.metrics
import testing
import unsafe as _

//x:linkname test_panic_nil runtime.TestPanicNil
export function test_panic_nil(mutable t: &testing::T) {
    t.run("default", function(t: &testing::T) {
        check_panic_nil(t, &runtime::PanicNilError {})
    })
    t.run("GODEBUG=panicnil=0", function(mutable t: &testing::T) {
        t.setenv("GODEBUG", "panicnil=0")
        check_panic_nil(t, &runtime::PanicNilError {})
    })
    t.run("GODEBUG=panicnil=1", function(mutable t: &testing::T) {
        t.setenv("GODEBUG", "panicnil=1")
        check_panic_nil(t, nil)
    })
}

//x:linkname check_panic_nil runtime.checkPanicNil
function check_panic_nil(mutable t: &testing::T, want: any) {
    let name = "/godebug/non-default-behavior/panicnil:events"
    let s: [metrics::Sample] = [metrics::Sample { name: name }]
    metrics::read(s)
    let v1 = s[0].value.uint64()
    defer function() {
        let e = recover()
        if reflect::type_of(e) != reflect::type_of(want) {
            println(e, want)
            t.errorf("recover() = %v, want %v", e, want)
            panic(e)
        }
        metrics::read(s)
        let v2 = s[0].value.uint64()
        if want == nil {
            if v2 != v1 + 1 {
                t.errorf("recover() with panicnil=1 did not increment metric %s", name)
            }
        } else {
            if v2 != v1 {
                t.errorf("recover() with panicnil=0 incremented metric %s: %d -> %d", name, v1, v2)
            }
        }
    }()
    panic(nil)
}

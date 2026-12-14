// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/gotrack_test.go
module http2

import fmt
import strings
import testing

export function test_goroutine_lock(mutable t: &testing::T) {
    let g = new_goroutine_lock()
    g.check()
    let saw_panic = Channel<any>::new()
    concurrently { function() {
        defer function() {
            saw_panic.send(recover())
        }()
        g.check()
    }() }
    let e = saw_panic.receive()
    if e == nil {
        t.common.fatal("did not see panic from check in other goroutine")
    }
    if not strings::contains(fmt::sprint(e), "wrong goroutine") {
        t.common.errorf("expected on see panic about running on the wrong goroutine; got %v", e)
    }
}

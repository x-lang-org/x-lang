// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/context/net_test.go
module context_test

import context
import net
import testing

export function test_deadline_exceeded_is_net_error(mutable t: &testing::T) {
    let (err, ok) = try_as<net::ErrorValue>(context::deadline_exceeded)
    if not ok {
        t.common.fatal("DeadlineExceeded does not implement net.Error")
    }
    if not err.timeout() or not err.temporary() {
        t.common.fatalf("Timeout() = %v, Temporary() = %v, want true, true", err.timeout(), err.temporary())
    }
}

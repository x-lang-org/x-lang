// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows && !android
// Test that the Go runtime still works if C code changes the signal stack.

// Translated from go1.27.5 src/cmd/cgo/internal/test/sigaltstack.go
module cgotest

import "C" as c
import runtime
import testing

function test_sigaltstack(mutable t: &testing::T) {
    when {
        runtime::GOOS == "solaris" | runtime::GOOS == "illumos" | runtime::GOOS == "ios" and runtime::GOARCH == "arm64" => {
            t.common.skipf("switching signal stack not implemented on %s/%s", runtime::GOOS, runtime::GOARCH)
        }
    }
    c::change_signal_stack()
    defer c::restore_signal_stack()
    defer function() {
        if recover() == nil {
            t.common.error("did not see expected panic")
        }
    }()
    let v = 1 / (c::zero() as integer)
    t.common.errorf("unexpected success of division by zero == %d", v)
}

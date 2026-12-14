// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !((ppc64 || ppc64le) && internal)
// Test that we can link together two different cgo packages that both
// use the same libgcc function.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue9510.go
module cgotest

import runtime
import testing
import cmd.cgo.internal.test.issue9510a
import cmd.cgo.internal.test.issue9510b

function test9510(mutable t: &testing::T) {
    if runtime::GOARCH == "arm" {
        t.common.skip("skipping because libgcc may be a Thumb library")
    }
    issue9510a::f(1, 1)
    issue9510b::f(1, 1)
}

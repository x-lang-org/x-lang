// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/cgo/internal/test/issue41761.x
module cgotest

import "C" as c
import cmd.cgo.internal.test.issue41761a
import testing

function test41761(t: &testing::T) {
    let x = issue41761a::T {}
    _ = (*c::struct_s41761)(x.x)
}

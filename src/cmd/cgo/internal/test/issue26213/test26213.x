// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue26213/test26213.go
module issue26213

import "C" as c
import testing

export function test26213(t: &testing::T) {
    let x1: c::Jobject = 0
    _ = x1
    let x2: c::Jclass = 0
    _ = x2
    let x3: c::Jthrowable = 0
    _ = x3
    let x4: c::Jstring = 0
    _ = x4
    let x5: c::Jarray = 0
    _ = x5
    let x6: c::JbooleanArray = 0
    _ = x6
    let x7: c::JbyteArray = 0
    _ = x7
    let x8: c::JcharArray = 0
    _ = x8
    let x9: c::JshortArray = 0
    _ = x9
    let x10: c::JintArray = 0
    _ = x10
    let x11: c::JlongArray = 0
    _ = x11
    let x12: c::JfloatArray = 0
    _ = x12
    let x13: c::JdoubleArray = 0
    _ = x13
    let x14: c::JobjectArray = 0
    _ = x14
    let x15: c::Jweak = 0
    _ = x15
}

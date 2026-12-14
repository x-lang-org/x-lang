// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/cmd/cgo/internal/test/cgo_linux_test.go
module cgotest

import runtime
import testing

export function test_setgid(mutable t: &testing::T) {
    if runtime::GOOS == "android" {
        t.common.skip("unsupported on Android")
    }
    test_setgid(t)
}

export function test_setgid_stress(mutable t: &testing::T) {
    if runtime::GOOS == "android" {
        t.common.skip("unsupported on Android")
    }
    test_setgid_stress(t)
}

export function test1435(t: &testing::T) {
    test1435(t)
}

export function test6997(t: &testing::T) {
    test6997(t)
}

export function test9400(t: &testing::T) {
    test9400(t)
}

export function test_build_id(t: &testing::T) {
    test_build_id(t)
}

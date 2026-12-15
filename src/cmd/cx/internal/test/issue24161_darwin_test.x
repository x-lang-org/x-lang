// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx

// X 0.0.3 — src/cmd/cx/internal/test/issue24161_darwin_test.x
module cxtest

import testing
import cmd.cx.internal.test.issue24161arg
import cmd.cx.internal.test.issue24161e0
import cmd.cx.internal.test.issue24161e1
import cmd.cx.internal.test.issue24161e2
import cmd.cx.internal.test.issue24161res

export function test24161_arg(t: &testing::T) {
    issue24161arg::test(t)
}

export function test24161_res(t: &testing::T) {
    issue24161res::test(t)
}

export function test24161_example0(t: &testing::T) {
    issue24161e0::test(t)
}

export function test24161_example1(t: &testing::T) {
    issue24161e1::test(t)
}

export function test24161_example2(t: &testing::T) {
    issue24161e2::test(t)
}

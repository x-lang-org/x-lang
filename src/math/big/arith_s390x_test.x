// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !math_big_pure_go

// Translated from go1.27.5 src/math/big/arith_s390x_test.go
module big

import testing

export function test_add_vv_no_vec(t: &testing::T) {
    set_during_test(t, &has_vx, false)
    test_add_vv(t)
}

export function test_sub_vv_no_vec(t: &testing::T) {
    set_during_test(t, &has_vx, false)
    test_sub_vv(t)
}

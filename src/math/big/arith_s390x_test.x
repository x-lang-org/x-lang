// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !math_big_pure_go

// X 0.0.2 — src/math/big/arith_s390x_test.x
module big

import testing
import unsafe as _

//x:linkname test_add_vv_no_vec math/big.TestAddVVNoVec
export function test_add_vv_no_vec(t: &testing::T) {
    set_during_test(t, &has_vx, false)
    test_add_vv(t)
}

//x:linkname test_sub_vv_no_vec math/big.TestSubVVNoVec
export function test_sub_vv_no_vec(t: &testing::T) {
    set_during_test(t, &has_vx, false)
    test_sub_vv(t)
}

// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !math_big_pure_go

// X 0.0.1 — src/math/big/arith_amd64_test.x
module big

import testing
import unsafe as _

//x:linkname test_add_mul_vvww_no_adx math/big.TestAddMulVVWWNoADX
export function test_add_mul_vvww_no_adx(t: &testing::T) {
    set_during_test(t, &has_adx, false)
    test_add_mul_vvww(t)
}

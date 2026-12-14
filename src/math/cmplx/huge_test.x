// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Disabled for s390x because it uses assembly routines that are not
// accurate for huge arguments.
//go:build !s390x

// Translated from go1.27.5 src/math/cmplx/huge_test.go
module cmplx

import testing

export function test_tan_huge(mutable t: &testing::T) {
    for (i, x) in huge_in {
        {
            let f = tan(x)
            if not c_soclose(tan_huge[i], f, 3e-15) {
                t.common.errorf("Tan(%g) = %g, want %g", x, f, tan_huge[i])
            }
        }
    }
}

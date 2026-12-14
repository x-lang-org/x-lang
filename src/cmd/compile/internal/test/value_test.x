// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/value_test.go
module test

import cmd.compile.internal.ssa
import cmd.compile.internal.types
import internal.buildcfg
import testing

export function test_can_ssa(mutable t: &testing::T) {
    let i64 = types::types[types::TINT64]
    let v128 = types::type_vec128
    let s1 = mkstruct(i64, mkstruct(i64, i64, i64, i64))
    if ssa::can_ssa(s1) {
        t.common.errorf("CanSSA(%v) returned true, expected false", s1)
    }
    let a1 = types::new_array(s1, 1)
    if ssa::can_ssa(a1) {
        t.common.errorf("CanSSA(%v) returned true, expected false", a1)
    }
    if buildcfg::experiment.flags.simd {
        let s2 = mkstruct(v128, v128, v128, v128)
        if not ssa::can_ssa(s2) {
            t.common.errorf("CanSSA(%v) returned false, expected true", s2)
        }
        let a2 = types::new_array(s2, 1)
        if not ssa::can_ssa(a2) {
            t.common.errorf("CanSSA(%v) returned false, expected true", a2)
        }
    }
}

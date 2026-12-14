// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/alias_test.go
module types2_test

import cmd.compile.internal.types2
import testing

export function test_issue74181(mutable t: &testing::T) {
    let src = "package p\n\ntype AB = A[B]\n\ntype _ struct {\n\t_ AB\n}\n\ntype B struct {\n\tf *AB\n}\n\ntype A[T any] struct{}\n"
    let mutable pkg = must_typecheck(src, nil, nil)
    let b = pkg.scope().lookup("B").type()
    {
        let (mutable n, ok) = try_as<&types2::Named>(b)
        if ok {
            {
                let (mutable s, ok) = try_as<&types2::Struct>(n.underlying())
                if ok {
                    let got = s.field(0).object.type()
                    let want = types2::new_pointer(pkg.scope().lookup("AB").type())
                    if not types2::identical(got, want) {
                        t.common.errorf("wrong type for f: got %v, want %v", got, want)
                    }
                    return
                }
            }
        }
    }
    t.common.errorf("unexpected type for B: %v", b)
}

export function test_partial_type_check_undeclared_alias_panic(mutable t: &testing::T) {
    let src = "package p\n\ntype A = B // undeclared\n"
    let (mutable pkg, _) = typecheck(src, nil, nil)
    let a = pkg.scope().lookup("A").type()
    {
        let (mutable alias, ok) = try_as<&types2::Alias>(a)
        if ok {
            let got = alias.rhs()
            let want = types2::typ[types2::INVALID]
            if not types2::identical(got, want) {
                t.common.errorf("wrong type for B: got %v, want %v", got, want)
            }
            return
        }
    }
    t.common.errorf("unexpected type for A: %v", a)
}

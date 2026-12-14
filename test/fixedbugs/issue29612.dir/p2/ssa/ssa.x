// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue29612.dir/p2/ssa/ssa.x
module ssa

export struct T {}

function (T).foo() {
}

interface Fooer {
    private function foo()
}

export function works(v: any) {
    when v is {
        any => {
            (assert_as<Fooer>(v)).foo()
        }
    }
}

export function panics(v: any) {
    when v is {
        any => {
            (assert_as<Fooer>(v)).foo()
            (assert_as<interface { private function foo() }>(v)).foo()
        }
    }
}

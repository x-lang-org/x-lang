// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Use the functions in one.go so that the inlined
// forms get type-checked.

// X 0.0.1 — test/fixedbugs/bug392.dir/pkg2.x
module pkg2

import "./one"
import unsafe as _

function use() {
    one::f1(nil)
    one::f2(nil)
    one::f3()
    one::f4(1)
    let t: &one::T = any::zero()
    t.m()
    t.mm()
}

export let v: [one::PB] = [any {}, any {}]

//x:linkname f main.F
export extern function f() -> &one::PB

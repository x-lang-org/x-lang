// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// See issue 44207.

// X 0.0.1 — test/reflectmethod7.x
module main

import reflect

export type S = integer

export function (s: S).m() {
}

function main() {
    let t = reflect::type_of(0 as S)
    let (fn, ok) = reflect::pointer_to(t).method_by_name("M")
    if not ok {
        panic("FAIL")
    }
    fn.func.call([reflect::new(t)])
}

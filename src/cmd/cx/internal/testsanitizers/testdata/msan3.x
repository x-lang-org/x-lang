// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c

//export GoFn
export function go_fn(mutable p_1: &C::Int) -> &C::Int {
    *p_1 = C::int(12345)
    return p_1
}

function main() {
    {
        let mutable r = C::f()
        if r != 1 {
            panic(r)
        }
    }
}

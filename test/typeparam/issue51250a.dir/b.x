// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51250a.dir/b.x
module b

import "./a"

export struct T {
    a: integer,
}

export let i: any = a::G<T> {}

//x:noinline
export function f(x: any) {
    when x is {
        a::G<T> => {
        }
        integer => {
            panic("bad")
        }
        float => {
            panic("bad")
        }
        _ => {
            panic("bad")
        }
    }
}

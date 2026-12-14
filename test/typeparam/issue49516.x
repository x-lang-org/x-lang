// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49516.x
module p

export struct Q<T> {
    s: [T],
}

export function (mutable q: &Q<T>).push(v: [T]...) {
    q.s = q.s.extend(v)
}

function push_n(push: (&Q<integer>, [integer]) -> unit, n: integer) {
    let mutable q = Q<integer> {}
    {
        let mutable i = 0
        while i < n {
            push(&q, i)
            i += 1
        }
    }
}

function f() {
    push_n((&Q<integer>)::push, 100)
}

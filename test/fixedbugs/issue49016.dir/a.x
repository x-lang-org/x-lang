// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49016.dir/a.x
module a

export interface Node {
    function position()
}

struct Noder {}

export function (Noder).position() {
}

export type Scope = {integer: [Node]}

export function (s: Scope).m1() -> Scope {
    {
        let (x, ok) = s[0]
        if ok {
            return (assert_as<struct { noder: Noder, export scope: Scope }>(x[0])).scope
        }
    }
    return nil
}

export function (s: Scope).m2() -> Scope {
    {
        let (x, ok) = s[0]
        if ok {
            let (st, _) = try_as<struct { noder: Noder, export scope: Scope }>(x[0])
            return st.scope
        }
    }
    return nil
}

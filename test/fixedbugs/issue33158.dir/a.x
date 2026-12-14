// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33158.dir/a.x
module a

export let mutable gs: string

export function m() -> string {
    {
        let s = getname("Fred")
        if s != "" {
            return s
        }
    }
    {
        let s = getname("Joe")
        if s != "" {
            return s
        }
    }
    return "Alex" as string
}

//x:noinline
function getname(s: string) -> string {
    return s + "foo"
}

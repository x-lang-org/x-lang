// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue30862.dir/b/b.x
module b

import "issue30862.dir/a"

export struct EmbedImported {
    export noitf_struct: a::NoitfStruct,
}

export function test() -> [string] {
    let mutable bad: [string] = []
    let mutable x = (&a::NoitfStruct::zero()) as any
    {
        let (_, ok) = try_as<interface { function no_interface_method() }>(x)
        if ok {
            bad = bad.appending("fail 1")
        }
    }
    x = (&EmbedImported {}) as any
    {
        let (_, ok) = try_as<interface { function no_interface_method() }>(x)
        if ok {
            bad = bad.appending("fail 2")
        }
    }
    return bad
}

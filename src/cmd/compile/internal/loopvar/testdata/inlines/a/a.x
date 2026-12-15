// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module a

import cmd.compile.internal.loopvar.testdata.inlines.b

export function f() -> [&integer] {
    let mutable s: [&integer] = nil
    {
        let mutable i = 0
        while i < 10 {
            s = s.appending(&i)
            i += 1
        }
    }
    return s
}

export function fb() -> [&integer] {
    let (mutable bf, _) = b::f()
    return bf
}

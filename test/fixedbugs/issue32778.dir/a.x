// Copyright 2019 The Go Authors. All rights reserved. Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue32778.dir/a.x
module a

import strings

export type Name = string

export type FullName = string

export function (n: FullName).name() -> Name {
    {
        let i = strings::last_index_byte(n as string, '.')
        if i >= 0 {
            return n[i + 1..] as Name
        }
    }
    return n as Name
}

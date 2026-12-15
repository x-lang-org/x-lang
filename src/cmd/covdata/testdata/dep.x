// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module dep

export function dep1() -> integer {
    return 42
}

export function p_dep(mutable x: integer) {
    if x != 1010101 {
        println(x)
    } else {
        panic("bad")
    }
}

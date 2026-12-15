// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module p

import "C" as c

export function f() -> &C::Char {
    let (mutable s, mutable err) = C::c_string("hi")
    if err != nil {
        println(err)
    }
    return s
}

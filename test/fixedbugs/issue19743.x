// errorcheck -0 -m -l
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19743.x
module foo

import reflect
import unsafe

type ImmutableBytes = [byte]

// Bug was failure to leak param b.
function to_string(mutable b: ImmutableBytes) -> string {
    let mutable s: string = ""
    if b.length() == 0 {
        return s
    }
    let mutable str_header = (&s) as unsafe::Pointer as &reflect::StringHeader
    str_header.data = ((&b) as unsafe::Pointer as &reflect::SliceHeader).data
    let l = b.length()
    str_header.len = l
    return s
}

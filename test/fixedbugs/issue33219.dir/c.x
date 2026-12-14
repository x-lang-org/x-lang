// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33219.dir/c.x
module c

import "./a"
import "./b"

export interface BI {
    function another(pxp: a::A) -> int32
}

//x:noinline
export function brs(sd: a::A, xyz: integer) -> &b::Service {
    let x = b::yes(sd, nil)
    return b::no(x, 1)
}

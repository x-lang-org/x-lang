// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33013.dir/c.x
module c

import "./a"
import "./b"

export interface BI {
    function something(s: int64) -> int64
    function another(pxp: a::G) -> int32
}

export function brs(sd: &b::ServiceDesc, server: BI, xyz: integer) -> &b::Service {
    return b::rs(sd, server, 7)
}

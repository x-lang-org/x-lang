// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug133.dir/bug2.x
module bug2

import "./bug1" as _
import "./bug0"

export struct T2 {
    t: bug0::T,
}

function fn(p: &T2) -> integer {
    return p.t.i
}

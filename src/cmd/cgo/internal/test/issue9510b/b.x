// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/cgo/internal/test/issue9510b/b.x
module issue9510b

import "C" as c

export function f(a: float, b: float) -> float {
    return c::csquare(c::double(a), c::double(b)) as float
}

// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue9510a/a.go
module issue9510a

import "C" as c

export function f(a: float, b: float) -> float {
    return c::csquare(c::double(a), c::double(b)) as float
}

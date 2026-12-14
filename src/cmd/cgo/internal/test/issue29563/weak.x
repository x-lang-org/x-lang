// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue29563/weak.go
module issue29563

import "C" as c

export function bar() -> integer {
    return (c::foo1() as integer) + (c::foo2() as integer)
}

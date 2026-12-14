// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that it's OK to have C code that does nothing other than
// initialize a global variable. This used to fail with gccgo.

// Translated from go1.27.5 src/cmd/cgo/internal/test/gcc68255/a.go
module gcc68255

import "C" as c

export function f() -> boolean {
    return c::v != nil
}

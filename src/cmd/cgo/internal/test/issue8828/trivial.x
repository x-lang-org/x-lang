// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue8828/trivial.go
module issue8828

import "C" as c

export function bar() {
    c::foo()
}

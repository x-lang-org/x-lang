// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/cgo/internal/test/issue8828/trivial.x
module issue8828

import "C" as c

export function bar() {
    c::foo()
}

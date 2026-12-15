// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/cgo/internal/test/issue23555a/a.x
module issue23555

import "C" as c

export function x() {
    c::free(c::malloc(10))
}

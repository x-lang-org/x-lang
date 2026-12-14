// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Failed to resolve typedefs consistently.
// No runtime test; just make sure it compiles.
// In separate directory to isolate #pragma GCC diagnostic.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue27340/a.go
module issue27340

import "C" as c

export function issue27340_go_func() {
    let mutable s: c::Issue27340Struct = any::zero()
    c::issue27340_c_func(c::issue27340_ptr(&s))
}

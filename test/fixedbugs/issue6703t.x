// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for cycles in the call of a pointer method expression.

// X 0.0.1 — test/fixedbugs/issue6703t.x
module ptrmethexprcall

export type T = integer

function (&T).pm() -> integer {
    _ = x
    return 0
}

let x = (&T)::pm(nil)

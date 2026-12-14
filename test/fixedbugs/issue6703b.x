// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for cycles in a function call.

// X 0.0.1 — test/fixedbugs/issue6703b.x
module funccall

function fx() -> integer {
    _ = x
    return 0
}

let x = fx()

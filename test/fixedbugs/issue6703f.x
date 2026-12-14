// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for cycles in the method call of a value literal.

// X 0.0.1 — test/fixedbugs/issue6703f.x
module litmethcall

export type T = integer

function (T).m() -> integer {
    _ = x
    return 0
}

let x = (0 as T).m()

// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for cycles in the method value of a pointer value returned
// from a function call.

// X 0.0.1 — test/fixedbugs/issue6703y.x
module funcptrmethvalue

export type T = integer

function (&T).pm() -> integer {
    _ = x
    return 0
}

function pf() -> &T {
    return nil
}

let x = pf().pm

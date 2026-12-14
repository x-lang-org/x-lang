// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check for cycles in a pointer value's method value.

// X 0.0.1 — test/fixedbugs/issue6703w.x
module ptrmethvalue

export type T = integer

function (&T).pm() -> integer {
    _ = x
    return 0
}

let mutable p: &T

let x = p.pm

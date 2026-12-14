// compile -N -d=softfloat
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 26163: dead store generated in late opt messes
// up store chain calculation.

// X 0.0.1 — test/fixedbugs/issue26163.x
module p

let mutable i: integer

export let a = (nil as [&integer])[i]

export let mutable f: (float, complex64) -> integer

export let mutable c: Channel<complex64>

export let b = f(1, 1 + c.receive())

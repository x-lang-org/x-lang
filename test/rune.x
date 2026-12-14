// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test rune constants, expressions and types.
// Compiles but does not run.

// X 0.0.1 — test/rune.x
module rune

let r0 = 'a'

let r1 = 'a' + 1

let r2 = 1 + 'a'

let r3 = 'a' * 2

let r4 = 'a' / 2

let r5 = 'a' << 1

let r6 = 'b' << 2

let mutable r7: int32

let r: [character] = [r0, r1, r2, r3, r4, r5, r6, r7]

let f0 = 1.2

let f1 = 1.2 / 'a'

let f = [f0, f1]

let i0 = 1

let i1 = 1 << '\x01'

let i = [i0, i1]

const MAX_RUNE = '\U0010FFFF'

let b0 = MAX_RUNE < r0

let b = [b0]

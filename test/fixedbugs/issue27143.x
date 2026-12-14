// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 27143: cmd/compile: erroneous application of walkinrange
// optimization for const over 2**63

// X 0.0.1 — test/fixedbugs/issue27143.x
module p

let mutable c: uint64

let b1: boolean = 0x7fffffffffffffff < c and c < 0x8000000000000000

let b2: boolean = c < 0x8000000000000000 and 0x7fffffffffffffff < c

let b3: boolean = 0x8000000000000000 < c and c < 0x8000000000000001

let b4: boolean = c < 0x8000000000000001 and 0x8000000000000000 < c

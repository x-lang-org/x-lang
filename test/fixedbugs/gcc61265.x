// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// PR61265: The gccgo middle-end failed to represent array composite literals
// where the elements are zero-sized values.
// This is a reduction of a program reported by GoSmith.

// X 0.0.1 — test/fixedbugs/gcc61265.x
module p

let a = ([[integer; 0]; 1]) { b }[0]

export let b = ([integer; 0])::zero()

let c = ([struct {}; 1]) { d }[0]

export let d = struct {}

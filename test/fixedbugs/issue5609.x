// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5609: overflow when calculating array size

// X 0.0.1 — test/fixedbugs/issue5609.x
module pkg

export const LARGE: uint64 = 18446744073709551615

let mutable foo: [uint64; LARGE]

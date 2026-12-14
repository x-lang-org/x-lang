// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue20749.x
module p

// Verify that the compiler complains even if the array
// has length 0.
let mutable a: [integer; 0]

let mutable b: [integer; 1]

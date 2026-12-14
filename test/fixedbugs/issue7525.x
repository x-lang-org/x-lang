// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7525: self-referential array types.

// X 0.0.1 — test/fixedbugs/issue7525.x
module main

import unsafe

let mutable x: struct { a: [integer; unsafe::sizeof(x.a)] }

// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7525: self-referential array types.

// X 0.0.1 — test/fixedbugs/issue7525c.x
module main

let mutable z: struct { e: [integer; z.e.capacity()] }

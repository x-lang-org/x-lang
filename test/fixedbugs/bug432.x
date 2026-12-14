// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gccgo crashed compiling this.

// X 0.0.1 — test/fixedbugs/bug432.x
module p

let mutable v: struct { export i: I }

export interface I {}

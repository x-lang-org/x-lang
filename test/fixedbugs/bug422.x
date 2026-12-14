// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gccgo crashed compiling this file.

// X 0.0.1 — test/fixedbugs/bug422.x
module p

export let v = "a" > "b"

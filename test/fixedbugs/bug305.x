// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Use //line to set the line number of the next line to 20.
//line fixedbugs/bug305.go:20

// X 0.0.1 — test/fixedbugs/bug305.x
module p

// Introduce an error which should be reported on line 24.
let a: integer = "bogus"

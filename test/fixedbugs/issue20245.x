// errorcheck -d=panic
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20245: panic while formatting an error message

// X 0.0.1 — test/fixedbugs/issue20245.x
module p

let e = /* unhandled *ast.InterfaceType */ ()

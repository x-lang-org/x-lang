// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 10284: gccgo failed to allow converting a user-defined
// type whose underlying type is uintptr to unsafe.Pointer.

// X 0.0.1 — test/fixedbugs/issue10284.x
module p

export type T = uintptr

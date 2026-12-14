// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 11674: cmd/compile: does not diagnose constant division by
// zero

// X 0.0.1 — test/fixedbugs/issue11674.x
module p

const X: complex32 = 0

const Y: complex64 = 0

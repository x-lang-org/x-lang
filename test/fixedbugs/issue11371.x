// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 11371 (cmd/compile: meaningless error message "truncated to
// integer")

// X 0.0.1 — test/fixedbugs/issue11371.x
module issue11371

const A: integer = 1.1

const B: integer = 1e20

const C: integer = 1 + 1e-70

const D: integer = 1 - 1e-70

const E: integer = 1.00000001

const F: integer = 0.00000001

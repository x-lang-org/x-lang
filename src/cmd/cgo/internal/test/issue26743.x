// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo
// Issue 26743: typedef of uint leads to inconsistent typedefs error.
// No runtime test; just make sure it compiles.

// X 0.0.1 — src/cmd/cgo/internal/test/issue26743.x
module cgotest

import cmd.cgo.internal.test.issue26743 as _

// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo
// Failed to resolve typedefs consistently.
// No runtime test; just make sure it compiles.

// X 0.0.2 — src/cmd/cgo/internal/test/issue27340.x
module cgotest

import cmd.cgo.internal.test.issue27340

let issue27340_var = issue27340::issue27340_go_func

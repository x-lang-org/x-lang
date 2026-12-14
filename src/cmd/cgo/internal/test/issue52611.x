// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo
// Issue 52611: inconsistent compiler behaviour when compiling a C.struct.
// No runtime test; just make sure it compiles.

// X 0.0.1 — src/cmd/cgo/internal/test/issue52611.x
module cgotest

import cmd.cgo.internal.test.issue52611a as _
import cmd.cgo.internal.test.issue52611b as _

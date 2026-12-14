// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo
// Test that we can have two identical cgo packages in a single binary.
// No runtime test; just make sure it compiles.

// X 0.0.1 — src/cmd/cgo/internal/test/issue23555.x
module cgotest

import cmd.cgo.internal.test.issue23555a as _
import cmd.cgo.internal.test.issue23555b as _

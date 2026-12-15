// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx
// Issue 52611: inconsistent compiler behaviour when compiling a C.struct.
// No runtime test; just make sure it compiles.

// X 0.0.3 — src/cmd/cx/internal/test/issue52611.x
module cxtest

import cmd.cx.internal.test.issue52611a as _
import cmd.cx.internal.test.issue52611b as _

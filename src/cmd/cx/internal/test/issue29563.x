// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx && !windows
// Issue 29563: internal linker fails on duplicate weak symbols.
// No runtime test; just make sure it compiles.

// X 0.0.3 — src/cmd/cx/internal/test/issue29563.x
module cxtest

import cmd.cx.internal.test.issue29563 as _

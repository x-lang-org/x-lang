// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx
// Issue 26430: incomplete typedef leads to inconsistent typedefs error.
// No runtime test; just make sure it compiles.

// X 0.0.3 — src/cmd/cx/internal/test/issue26430.x
module cxtest

import cmd.cx.internal.test.issue26430 as _

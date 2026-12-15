// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx
// Test that we can have two identical cx packages in a single binary.
// No runtime test; just make sure it compiles.

// X 0.0.3 — src/cmd/cx/internal/test/issue23555.x
module cxtest

import cmd.cx.internal.test.issue23555a as _
import cmd.cx.internal.test.issue23555b as _

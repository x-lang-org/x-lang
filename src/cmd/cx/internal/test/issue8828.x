// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx
// Issue 8828: compiling a file with -compiler=gccgo fails if a .c file
// has the same name as compiled directory.

// X 0.0.3 — src/cmd/cx/internal/test/issue8828.x
module cxtest

import cmd.cx.internal.test.issue8828

function p() {
    issue8828::bar()
}

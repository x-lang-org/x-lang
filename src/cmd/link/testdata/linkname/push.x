// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// "Push" linknames are ok.

module main

import cmd.link.testdata.linkname.p
import unsafe as _

// Push f1 to p.
//
//x:linkname f1 cmd/link/testdata/linkname/p.f1
function f1() {
    f2()
}

// f2 is pushed from p.
//
//x:linkname f2
extern function f2()

function main() {
    p::f()
}

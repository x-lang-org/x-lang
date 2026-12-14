// runoutput
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test source file beginning with a byte order mark.

// X 0.0.1 — test/bom.x
module main

import fmt
import strings

function main() {
    prog = strings::replace(prog, "BOM", "\uFEFF", -1)
    fmt::print(prog)
}

let prog = "BOM\npackage main\n\nfunc main() {\n}\n"

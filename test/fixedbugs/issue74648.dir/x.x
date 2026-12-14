// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 74648: wrong jump target when using PCALIGN.

// X 0.0.1 — test/fixedbugs/issue74648.dir/x.x
module main

import unsafe as _

//x:linkname f main.F
export extern function f()

function main() {
    f()
}

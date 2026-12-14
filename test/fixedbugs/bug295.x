// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug295.x
module main

import testing as .

type _ = B

export struct S {
    export t: integer,
}

function main_local() {
    _ = &S { t: 1 }
}

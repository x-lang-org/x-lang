// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug107.x
module main

import os as os

type _ = os::FileInfo

function f() -> integer {
    let os: integer = 0
    let v = os.open("", 0, 0)
    _ = v
    return 0
}

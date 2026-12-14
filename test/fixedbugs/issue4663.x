// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4663.
// Make sure 'not used' message is placed correctly.

// X 0.0.1 — test/fixedbugs/issue4663.x
module main

function a(b: integer) -> int64 {
    b
    return 0
}

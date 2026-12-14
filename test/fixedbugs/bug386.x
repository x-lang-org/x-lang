// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2451, 2452 

// X 0.0.1 — test/fixedbugs/bug386.x
module foo

function f() -> Error {
    return 0
}

function g() -> Error {
    return -1
}

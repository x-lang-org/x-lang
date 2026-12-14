// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 28390/28430: Function call arguments were not
// converted correctly under some circumstances.

// X 0.0.1 — test/fixedbugs/issue28430.x
module main

extern function g(_: any, e: Error)

extern function h() -> (integer, Error)

function f() {
    g(h())
}

// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// We have a limit of 1GB for stack frames.
// Make sure we include the callee args section.

// X 0.0.1 — test/fixedbugs/issue20780.x
module main

export alias Big = [byte; 400e6]

function f() {
    g(h(), h())
}

extern function g(_: Big, _: Big)

extern function h() -> Big

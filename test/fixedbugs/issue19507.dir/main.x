//x:build arm
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we can compile assembly with DIV and MOD in it.
// They get rewritten to runtime calls on GOARM=5.

// X 0.0.1 — test/fixedbugs/issue19507.dir/main.x
module main

extern function f(x: uint32, y: uint32)

function main() {
    f(5, 8)
}

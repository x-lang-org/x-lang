// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue70175.x
module main

function f() {
    label '_:
    label '_:
}

function main() {
    f()
}

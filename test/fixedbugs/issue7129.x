// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7129: inconsistent "wrong arg type" error for multivalued g in f(g())

// X 0.0.1 — test/fixedbugs/issue7129.x
module main

function f(_: integer) {
}

function g() -> boolean {
    return true
}

function h(_: integer, _: integer) {
}

function main() {
    f(g())
    f(true)
    h(true, true)
}

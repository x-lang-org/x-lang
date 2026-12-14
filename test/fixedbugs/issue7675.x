// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7675: fewer errors for wrong argument count

// X 0.0.1 — test/fixedbugs/issue7675.x
module p

extern function f(_: string, _: integer, _: float, _: string)

extern function g(_: string, _: integer, _: float, _: [string]...)

function main() {
    f(1, 0.5, "hello")
    f("1", 2, 3.1, "4")
    f(1, 0.5, "hello", 4, 5)
    g(1, 0.5)
    g("1", 2, 3.1)
    g(1, 0.5, [3, 4]...)
    g("1", 2, 3.1, "4", "5")
    g(1, 0.5, "hello", 4, [5, 6]...)
}

// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue17596.x
module foo

export interface T {
    private function foo()
}

extern function f() -> (T, integer)

function g(mutable v: any) -> (any, integer) {
    let mutable x: integer = 0
    (v, x) = f()
    return (v, x)
}

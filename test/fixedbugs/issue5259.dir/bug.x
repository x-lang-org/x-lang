// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5259.dir/bug.x
module bug

export struct S {
    export f: () -> unit,
}

export interface X {
    function bar()
}

export function foo(x: X) -> &S {
    return &S { f: x.bar }
}

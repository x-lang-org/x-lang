// compile -d=libfuzzer
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue69825.x
module main

export struct T {
    export a: A,
}

export function (self_recv: &T).foo(s: [string; 2]) {
    self_recv.a.foo(s)
}

export struct A {}

//x:noinline
export function (a: &A).foo(s: [string; 2]) {
}

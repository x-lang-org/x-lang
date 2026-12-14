// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue60945.dir/a.x
module a

export struct S {}

function call_closure(closure: () -> unit) {
    closure()
}

export function (s: &S).m() {
    call_closure(function() {
        defer f(s.m_inner)
    })
}

function (s: &S).m_inner() {
}

//x:noinline
function f(a: [any]...) {
}

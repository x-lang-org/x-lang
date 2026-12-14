// compile
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that code compiles without
// "internal error: ... recorded as live on entry" errors
// from the liveness code.
//
// This code contains methods or other construct that
// trigger the generation of wrapper functions with no
// clear line number (they end up using line 1), and those
// would have annotations printed if we used -live=1,
// like the live.go test does.
// Instead, this test relies on the fact that the liveness
// analysis turns any non-live parameter on entry into
// a compile error. Compiling successfully means that bug
// has been avoided.

// X 0.0.1 — test/live1.x
module main

export struct T {}

export extern function (t: &T).m() -> &integer

export struct T1 {
    export t: &T,
}

export function (self_recv: T1).m() -> &integer {
    return self_recv.t.m()
}

function f1(pkg: string, typ: string, meth: string) {
    panic("value method " + pkg + "." + typ + "." + meth + " called using nil *" + typ + " pointer")
}

function f2() -> any {
    return &integer::zero()
}

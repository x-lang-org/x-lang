// errorcheck -0 -live -wb=0
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// liveness tests with inlining ENABLED
// see also live.go.

// X 0.0.1 — test/live2.x
module main

import unsafe as _

extern function printnl()

//x:linkname use_t40 main.useT40
//x:noescape
extern function use_t40(_: &T40)

export struct T40 {
    m: {integer: integer},
}

//x:linkname new_t40 main.newT40
function new_t40() -> &T40 {
    let mutable ret = T40 {}
    ret.m = ({integer: integer})::with_capacity(42)
    return &ret
}

function bad40() {
    let t = new_t40()
    printnl()
    use_t40(t)
}

function good40() {
    let mutable ret = T40 {}
    ret.m = ({integer: integer})::with_capacity(42)
    let t = &ret
    printnl()
    use_t40(t)
}

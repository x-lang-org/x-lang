// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4932.dir/state.x
module state

import "./foo"

export function public() {
    let mutable s = Settings {}
    s.op()
}

export struct State {}

function (s: &State).x(_: &Settings) {
}

export struct Settings {}

function (c: &Settings).x() {
    run([any {}])
}

function run(_: [foo::Op]) {
}

function (s: &Settings).op() -> foo::Op {
    return foo::Op {}
}

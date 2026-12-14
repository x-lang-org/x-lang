// compile
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue74888.x
module main

export struct P {
    q: struct {},
    p: &integer,
}

function f(x: any) {
    h(assert_as<P>(x))
}

//x:noinline
function h(_: P) {
}

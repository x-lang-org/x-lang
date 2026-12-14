// asmcheck
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue60324.x
module codegen

function main() {
    f(1)()
    g(2)()
    h(3)()
    f(4)()
}

function f(x: integer) -> () -> unit {
    return g(x)
}

function g(x: integer) -> () -> unit {
    return h(x)
}

function h(x: integer) -> () -> unit {
    return function() {
        recover()
    }
}

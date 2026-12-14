// errorcheck -0 -m -l
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue39292.x
module p

type T = [&integer; 20000]

function (T).f() {
}

function x() {
    let x = T::zero().f
    x()
}

function y() {
    let mutable i: integer = 0
    let y = (&T { &i }).f
    y()
}

function z() {
    let mutable i: integer = 0
    let z = T { &i }.f
    z()
}

// Should match cmd/compile/internal/ir/cfg.go:MaxStackVarSize.
const MAX_STACK = 128 * 1024

function w(i: integer) -> byte {
    let x: [byte; MAX_STACK] = ([byte; 131072])::zero()
    let y: [byte; MAX_STACK + 1] = ([byte; 131073])::zero()
    return x[i] + y[i]
}

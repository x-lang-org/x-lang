// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15572.dir/b.x
module b

import "./a"

export function f() {
    a::f()
    a::fi()
}

export function fp() {
    a::fp()
    a::fip()
}

export function gp() {
    a::gp()
    a::gip()
}

export function hp() {
    a::hp()
    a::hip()
}

// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug231.x
module main

export interface I {
    private function m()
}

export struct T {
    m: () -> unit,
}

export struct M {}

function (M).m() {
}

function main() {
    let t = T {}
    let m = M {}
    let mutable i: I = nil
    i = m
    i = t
    _ = i
}

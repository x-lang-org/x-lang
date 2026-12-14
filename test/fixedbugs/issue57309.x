// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue57309.x
module main

export interface I {
    function m()
}

export struct S {}

export function (&S).m() {
}

function main() {
    function() {
        ((&S {}) as I).m()
    }()
}

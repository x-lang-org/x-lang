// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that fields hide promoted methods.
// https://golang.org/issue/4365

// X 0.0.1 — test/fixedbugs/issue4365.x
module main

export interface T {
    function m()
}

export struct M {}

export function (M).m() {
}

export struct Foo {
    export m: M,
}

function main() {
    let v: T = Foo {}
    _ = v
}

// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue17645.x
module main

export struct Foo {
    export x: integer,
}

function main() {
    let s: [integer] = nil
    s.appending(Foo { x: "" })
}

// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug058.x
module main

export struct Box {}

let mutable m: {string: &Box}

function main() {
    let mutable m = ({string: &Box})::new()
    let s = "foo"
    let x: &Box = nil
    m[s] = x
}

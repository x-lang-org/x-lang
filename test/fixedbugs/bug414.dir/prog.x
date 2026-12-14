// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug414.dir/prog.x
module main

import "./p1"

export struct MyObject {
    export fer: p1::Fer,
}

function main() {
    let b: p1::Fer = &p1::Object {}
    p1::print_fer(b)
    let c: p1::Fer = &MyObject { fer: b }
    p1::print_fer(c)
}

// Copyright 2021 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue44330.dir/b.x
module main

import "./a"

export struct Term {
    top: &a::Table,
}

//x:noinline
export function new_fred() -> &Term {
    let table = a::new_table()
    return &Term { top: table }
}

function main() {
    new_fred()
}

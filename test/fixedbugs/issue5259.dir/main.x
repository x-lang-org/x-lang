// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5259.dir/main.x
module main

import "./bug"

type Foo = integer

export function (f: &Foo).bar() {
}

function main() {
    bug::foo(&Foo::zero())
}

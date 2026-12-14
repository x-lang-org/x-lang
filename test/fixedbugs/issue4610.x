// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4610.x
module main

struct Bar {
    x: integer,
}

function main() {
    let foo = Bar {}
    _ = &Foo {}
}

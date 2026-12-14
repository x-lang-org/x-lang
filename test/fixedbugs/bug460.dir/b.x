// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug460.dir/b.x
module b

import "./a"

let mutable x: a::Foo

function main() {
    x.int = 20
    x.int8 = 20
    x.error = nil
    x.rune = 'a'
    x.byte = 20
}

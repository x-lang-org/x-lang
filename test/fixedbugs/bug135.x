// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug135.x
module main

export interface Foo {}

export struct T {}

function (t: &T).foo() {
}

function main() {
    let t = &T {}
    let i: any = nil
    let (f, ok) = try_as<Foo>(i)
    (_, _, _) = (t, f, ok)
}

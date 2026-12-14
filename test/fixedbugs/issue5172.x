// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5172: spurious warn about type conversion on broken type inside go and defer

// X 0.0.1 — test/fixedbugs/issue5172.x
module main

struct Foo {
    x: Bar,
}

export struct T {}

export function (t: T).bar() {
}

function main() {
    let f = Foo {}
    concurrently { f.bar() }
    defer f.bar()
    let t = T { 1 }
    concurrently { t.bar() }
}

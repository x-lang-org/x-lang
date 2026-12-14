// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18636.x
module main

import runtime.debug

export struct Foo {
    export a: [byte; 1 << 20],
    export b: string,
}

function run(c: Channel<boolean>) {
    let mutable f = &Foo {}
    *f = Foo { b: "hello" }
    c.send(true)
}

function main() {
    debug::set_max_stack(1 << 16)
    let c = Channel<boolean>::new()
    concurrently { run(c) }
    c.receive()
}

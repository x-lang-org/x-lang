// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4964.dir/a.x
module a

let mutable global: &integer

let mutable global2: &integer

export struct T {
    export pointer: &integer,
}

//x:noinline
export function store(t: &T) {
    global = t.pointer
}

//x:noinline
export function store2(t: &T) {
    global2 = t.pointer
}

export function get() -> &integer {
    return global
}

// errorcheck -0 -d=tailcall=1
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/tailcall.x
module p

//x:noinline
export function (f: &Foo).get2_vals() -> [integer; 2] {
    return ([integer; 2]) { f.val, f.val + 1 }
}

export function (f: &Foo).get3_vals() -> [integer; 3] {
    return ([integer; 3]) { f.val, f.val + 1, f.val + 2 }
}

export struct Foo {
    export val: integer,
}

export struct Bar {
    int64: int64,
    export foo: &Foo,
    string: string,
}

export function (self_recv: Bar).get2_vals() -> [integer; 2] {
    return self_recv.foo.get2_vals()
}

export function (self_recv: Bar).get3_vals() -> [integer; 3] {
    return self_recv.foo.get3_vals()
}

let mutable i: any

function init() {
    i = Bar { int64: 1, foo: nil, string: "first" }
}

// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47797.x
module p

export struct Foo<T> {
    export val: T,
}

export function (f: Foo<T>).bat() {
}

export struct Bar {
    export foo: Foo<integer>,
}

export function (self_recv: Bar).bat() {
    self_recv.foo.bat()
}

function foo() {
    let b = Bar {}
    b.foo.bat()
}

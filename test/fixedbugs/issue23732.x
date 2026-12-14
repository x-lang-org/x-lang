// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 23732: Give better details about which struct
// initializer has the wrong number of values.

// X 0.0.1 — test/fixedbugs/issue23732.x
module main

export struct Foo {
    export a: integer,
    export b: integer,
    export c: any,
    export bar: Bar,
}

export struct Bar {
    export a: string,
}

function main() {
    _ = Foo { a: 1, b: 2, c: 3 }
    _ = Foo { a: 1, b: 2, c: 3, bar: Bar { a: "A" } }
    _ = Foo { a: 1, b: 2, c: Bar { a: "A" } }
}

// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug460.dir/a.x
module a

export struct Foo {
    int: integer,
    int8: int8,
    error_field: Error,
    rune: character,
    byte: byte,
}

export function (self_recv: Foo).error() -> string {
    return self_recv.error_field.error()
}

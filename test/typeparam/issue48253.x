// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48253.x
module main

import reflect

export struct A<T> {
    export b: B<integer>,
}

export function (self_recv: A<T>).bat() {
    self_recv.b.bat()
}

export struct B<T> {}

export function (b: B<T>).bat() {
    let t = &T::zero()
    {
        let tt = reflect::type_of(t)
        if tt.kind() != reflect::POINTER or tt.elem().kind() != reflect::INT {
            panic("unexpected type, want: *int, got: " + tt.string())
        }
    }
}

export struct Foo {
    export a: A<string>,
}

export function (self_recv: Foo).bat() {
    self_recv.a.b.bat()
}

function main() {
    Foo {}.a.b.bat()
    Foo {}.a.b.bat()
    Foo {}.a.b.bat()
}

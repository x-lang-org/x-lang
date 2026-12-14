// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue54535.x
module main

struct Node<T> {
    items: Items<T>,
    children: Items<&Node<T>>,
}

function (n: &Node<T>).f(i: integer, j: integer) -> boolean {
    if n.children[i].items.length() < j {
        return false
    }
    return true
}

type Items<T> = [T]

function main() {
    _ = Node<integer> {}
    _ = f<integer>
}

struct S<T, U> {
    a: T,
    c: U,
}

function f<T>() {
    let x = S<&struct { b: T }, &struct { d: integer }> {}
    _ = x.a.b
    _ = x.c.d
}

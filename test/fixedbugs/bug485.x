// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo chose the wrong embedded method when the same type appeared
// at different levels and the correct choice was not the first
// appearance of the type in a depth-first search.

// X 0.0.1 — test/fixedbugs/bug485.x
module main

type Embedded = string

function (s: Embedded).val() -> string {
    return s as string
}

export struct A {
    embedded: Embedded,
}

function (self_recv: A).val() -> string {
    return self_recv.embedded.val()
}

export struct B {
    export a: A,
    embedded: Embedded,
}

function (self_recv: B).val() -> string {
    return self_recv.embedded.val()
}

function main() {
    let b = &B { a: A { embedded: "a" }, embedded: "b" }
    let s = b.embedded.val()
    if s != "b" {
        panic(s)
    }
}

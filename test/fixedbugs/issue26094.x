// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue26094.x
module main

import strings

export let mutable x: any

export struct T {}

function scopes() {
    let (p, ok) = try_as<Error>(recover())
    if ok and strings::contains(p.error(), "different scopes") {
        return
    }
    panic(p)
}

export function f1() {
    struct T {}
    x = T {}
}

export function f2() {
    struct T {}
    defer scopes()
    _ = assert_as<T>(x)
}

export function f3() {
    defer scopes()
    _ = assert_as<T>(x)
}

export function f4() {
    x = T {}
}

function main() {
    f1()
    f2()
    f3()
    f4()
    f2()
}

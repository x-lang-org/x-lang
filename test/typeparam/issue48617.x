// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48617.x
module main

export interface Foo<T> {
    function create_bar() -> Bar<T>
}

export type Bar<T> = () -> Bar<T>

export function (f: Bar<T>).create_bar() -> Bar<T> {
    return f
}

function abc<T>() {
    let b: Bar<T> = function() -> Bar<T> {
        let b: Bar<T> = nil
        return b
    }
    b()
}

function main() {
    abc<integer>()
}

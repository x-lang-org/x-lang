// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48838.x
module main

function main() {
    check<string>()
}

function check<T>() {
    let result: Setter<T> = nil
    when result is {
        FooA<T> => {
        }
        FooB<T> => {
        }
    }
}

interface Setter<T> {
    function set(_: T)
}

struct FooA<T> {}

export function (FooA<T>).set(_: T) {
}

struct FooB<T> {}

export function (FooB<T>).set(_: T) {
}

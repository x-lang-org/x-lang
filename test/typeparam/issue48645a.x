// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48645a.x
module main

import fmt
import reflect

export struct Stream<T> {}

export function (s: Stream<T>).drop_while() -> Stream<T> {
    return pipe<T, T>(s)
}

export function pipe<T, R>(s: Stream<T>) -> Stream<R> {
    let it = function(fn: (R) -> boolean) {
    }
    fmt::println(reflect::type_of(it).string())
    return Stream<R> {}
}

function main() {
    let mutable s = Stream<integer> {}
    s = s.drop_while()
}

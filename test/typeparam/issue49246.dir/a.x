// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49246.dir/a.x
module a

export struct R<T> {
    v: T,
}

export function (r: R<T>).self() -> R<T> {
    return R<T> {}
}

export type Fn<T> = () -> R<T>

export function x() -> R<integer> {
    let r = R<integer> {}
    return r.self()
}

export function y<T>(a: Fn<T>) -> Fn<integer> {
    return function() -> R<integer> {
        let r = R<integer> {}
        return r.self()
    }
}

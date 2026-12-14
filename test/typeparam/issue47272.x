// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47272.x
module main

import errors
import fmt

export struct Option<T> {
    ok: boolean,
    val: T,
}

export function (o: Option<T>).string() -> string {
    if o.ok {
        return fmt::sprintf("Some(%v)", o.val)
    }
    return "None"
}

export function some<T>(val: T) -> Option<T> {
    return Option<T> { ok: true, val: val }
}

export function none<T>() -> Option<T> {
    return Option<T> { ok: false }
}

export struct Result<T, E> {
    ok: boolean,
    val: T,
    err: E,
}

export function (r: Result<T, E>).string() -> string {
    if r.ok {
        return fmt::sprintf("Ok(%v)", r.val)
    }
    return fmt::sprintf("Err(%v)", r.err)
}

export function ok<T, E>(val: T) -> Result<T, E> {
    return Result<T, E> { ok: true, val: val }
}

export function err<T, E>(err: E) -> Result<T, E> {
    return Result<T, E> { ok: false, err: err }
}

function main() {
    let a = some<integer>(1)
    let b = none<integer>()
    fmt::println(a, b)
    let x = ok<integer, Error>(1)
    let y = err<integer, Error>(errors::new("test"))
    fmt::println(x, y)
    (_, _, _, _) = (a, b, x, y)
}

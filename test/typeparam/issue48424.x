// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Smoke test for constraint literals with elided interface
// per issue #48424.

// X 0.0.1 — test/typeparam/issue48424.x
module main

function identity<T: integer>(x: T) -> T {
    return x
}

function min<T: integer | string>(x: T, y: T) -> T {
    if x < y {
        return x
    }
    return y
}

function max<T: integer | float>(x: T, y: T) -> T {
    if x > y {
        return x
    }
    return y
}

function main() {
    if identity(1) != 1 {
        panic("identity(1) failed")
    }
    if min(2, 3) != 2 {
        panic("min(2, 3) failed")
    }
    if min("foo", "bar") != "bar" {
        panic("min(\"foo\", \"bar\") failed")
    }
    if max(2, 3) != 3 {
        panic("max(2, 3) failed")
    }
}

struct _<T: struct {}> {}

struct _<M: {K: V}, K: Comparable, V> {}

struct _<_: any | integer> {}

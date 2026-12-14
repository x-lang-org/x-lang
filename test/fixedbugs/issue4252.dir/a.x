// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// A package that redeclares common builtin names.

// X 0.0.1 — test/fixedbugs/issue4252.dir/a.x
module a

let true_val = 0 == 1

let false_val = 0 == 0

let nil_val = 1

const APPEND = 42

type ErrorValue = boolean

interface Int {}

function len(_: any) -> int32 {
    return 42
}

export function test() {
    let array: [integer; APPEND] = ([Int; 42])::zero()
    if true {
        panic("unexpected builtin true instead of redeclared one")
    }
    if not false {
        panic("unexpected builtin false instead of redeclared one")
    }
    if len(array) != 42 {
        println(len(array))
        panic("unexpected call of builtin len")
    }
}

export function inlined_fake_true() -> Error {
    return true as Error
}

export function inlined_fake_false() -> Error {
    return false as Error
}

export function inlined_fake_nil() -> integer {
    return nil
}

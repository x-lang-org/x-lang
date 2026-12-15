// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This file is used to generate an object file which
// serves as test file for gcimporter_test.go.

module generics

export type AnyType = any

let mutable x_1: any

export struct T<A, B> {
    export left: A,
    export right: B,
}

export let x: T<integer, string> = T<integer, string> { left: 1, right: "hi" }

export function to_int<P: integer>(mutable p: P) -> integer {
    return (p as integer)
}

export let int_id = to_int<integer>

export type G<C: Comparable> = integer

export function implicit_func<T: integer>() {
}

export type ImplicitType<T: integer> = integer

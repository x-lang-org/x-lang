// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52590.dir/a.x
module a

import unsafe

export function append() {
    _ = append(append_args())
}

export function delete() {
    delete(delete_args())
}

export function print() {
    print(ints())
}

export function println() {
    println(ints())
}

export function complex() {
    _ = complex(float64s())
}

export function copy() {
    copy(slices())
}

export function unsafe_add() {
    _ = unsafe::add(unsafe_add_inner())
}

export function unsafe_slice() {
    _ = unsafe::slice(unsafe_slice_inner())
}

function append_args() -> ([integer], integer) {
    return ([], 0)
}

function delete_args() -> ({integer: integer}, integer) {
    return (({integer: integer})::new(), 0)
}

function ints() -> (integer, integer) {
    return (1, 1)
}

function float64s() -> (float, float) {
    return (0, 0)
}

function slices() -> ([integer], [integer]) {
    return ([], [])
}

function unsafe_add_inner() -> (unsafe::Pointer, integer) {
    return (nil, 0)
}

function unsafe_slice_inner() -> (&byte, integer) {
    let mutable p: [byte; 10] = ([byte; 10])::zero()
    return (&p[0], 0)
}

// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54911.x
module main

export type Set<T: Comparable> = {T: struct {}}

export function (s: Set<T>).add() -> Set<T> {
    return s
}

export function (s: Set<T>).copy() -> Set<T> {
    return Set<T>::add(s)
}

function main() {
    _ = { 42: struct {} }
}

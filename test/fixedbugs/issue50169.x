// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue50169.x
module main

function main() {
    let x: Value = nil
    new_scanner().scan(x)
}

export type Value = any

export interface Scanner {
    function scan(_: any) -> Error
}

export function new_scanner() -> Scanner {
    return &T {}
}

struct T {}

export function (&T).scan(_: any) -> Error {
    return nil
}

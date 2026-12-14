// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue54537.x
module main

function main() {
    _ = f<boolean>
    let x: string = ""
    _ = g(x == "foo")
}

export function f<T: boolean>(x: string) {
    x == "foo"
}

export function g<T>(mutable t: T) -> &T {
    return &t
}

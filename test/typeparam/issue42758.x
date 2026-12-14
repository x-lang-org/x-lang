// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue42758.x
module main

export function f<T: integer, U: integer>() -> any {
    when nil as any is {
        0 as integer | 0 as T | 0 as U => {
        }
    }
    return { 0 as integer: 0, 0 as T: 0, 0 as U: 0 }
}

function main() {
    f<integer, integer>()
}

// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug028.x
module main

export function alloc(i: integer) -> integer {
    when i is {
        1 => {
            return 1
        }
        10 => {
            return 10
        }
        _ => {
            return 5
        }
    }
    return 0
}

function main() {
    let s = alloc(7)
    if s != 5 {
        panic("bad")
    }
}

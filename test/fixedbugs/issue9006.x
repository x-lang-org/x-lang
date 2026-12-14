// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9006.x
module main

export struct T1 {
    export x: integer,
}

export function new_t1(x: integer) -> T1 {
    return T1 { x: x }
}

export type T2 = integer

export function new_t2(x: integer) -> T2 {
    return x as T2
}

function main() {
    when T1 {} is {
        new_t1(1) => {
            panic("bad1")
        }
        new_t1(0) => {
        }
        _ => {
            panic("bad2")
        }
    }
    when 0 as T2 is {
        new_t2(2) => {
            panic("bad3")
        }
        new_t2(0) => {
        }
        _ => {
            panic("bad4")
        }
    }
}

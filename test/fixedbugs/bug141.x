// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug141.x
module main

import os

export struct S {
    i: integer,
}

export function (p: &S).get() -> integer {
    return p.i
}

export interface Empty {}

export interface Getter {
    function get() -> integer
}

function f1(p: Empty) {
    {
        let x = p
        when x is {
            _ => {
                println("failed to match interface", x)
                os::exit(1)
            }
            Getter => {
                break
            }
        }
    }
}

function main() {
    let mutable s = S {}
    f1(&s)
}
